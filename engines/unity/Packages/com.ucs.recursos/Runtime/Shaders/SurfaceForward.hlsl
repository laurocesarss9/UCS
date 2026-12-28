#ifndef UCS_SURFACE_FORWARD_INCLUDED
#define UCS_SURFACE_FORWARD_INCLUDED

#include "Surface.hlsl"
#include "Packages/com.unity.render-pipelines.core/ShaderLibrary/Color.hlsl"
#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

struct Attributes
{
    float4 positionOS : POSITION;
    float3 normalOS : NORMAL;
    float4 tangentOS : TANGENT;
    float2 uv : TEXCOORD0;
    half4 color : COLOR;
    UNITY_VERTEX_INPUT_INSTANCE_ID
};

struct Varyings
{
    float4 positionCS : SV_POSITION;
    float2 uv : TEXCOORD0;
    float3 positionWS : TEXCOORD1;
    half3 normalWS : TEXCOORD2;
    half fog : TEXCOORD3;
#if defined(_VERTEX_COLOR)
    half3 paint : TEXCOORD4;
#endif
#if defined(_NORMALMAP)
    half4 tangentWS : TEXCOORD5;
#endif
#if defined(_ADDITIONAL_LIGHTS_VERTEX)
    half3 lamps : TEXCOORD6;
#endif
    UNITY_VERTEX_INPUT_INSTANCE_ID
    UNITY_VERTEX_OUTPUT_STEREO
};

Varyings SurfaceVertex(Attributes input)
{
    Varyings output = (Varyings)0;
    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_TRANSFER_INSTANCE_ID(input, output);
    UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

    VertexPositionInputs position = GetVertexPositionInputs(input.positionOS.xyz);
    output.positionCS = position.positionCS;
    output.positionWS = position.positionWS;
    output.normalWS = TransformObjectToWorldNormal(input.normalOS);
    output.uv = TRANSFORM_TEX(input.uv, _BaseMap);
    output.fog = ComputeFogFactor(position.positionCS.z);
#if defined(_VERTEX_COLOR)
    output.paint = FastSRGBToLinear(input.color.rgb);      // o arquivo guarda a cor como se vê na tela
#endif
#if defined(_NORMALMAP)
    output.tangentWS = half4(TransformObjectToWorldDir(input.tangentOS.xyz), input.tangentOS.w * GetOddNegativeScale());
#endif
#if defined(_ADDITIONAL_LIGHTS_VERTEX)
    output.lamps = VertexLighting(position.positionWS, output.normalWS);
#endif
    return output;
}

SurfaceData ReadSurface(Varyings input)
{
    SurfaceData surface = (SurfaceData)0;
    half4 color = _BaseColor;
#if defined(_BASEMAP)
    color *= SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, input.uv);
#endif
#if defined(_VERTEX_COLOR)
    half3 paint = input.paint;
    #if defined(_TINT_MASK)
    paint = lerp(half3(1.0, 1.0, 1.0), paint, SAMPLE_TEXTURE2D(_TintMask, sampler_BaseMap, input.uv).r);
    #endif
    color.rgb *= paint;
#endif
    surface.albedo = color.rgb;
    surface.alpha = color.a;
    surface.metallic = _Metallic;
    surface.smoothness = _Smoothness;
    surface.occlusion = 1.0;
#if defined(_METALLICSPECGLOSSMAP)
    half4 finish = SAMPLE_TEXTURE2D(_MetallicGlossMap, sampler_BaseMap, input.uv);      // metal, oclusão, -, lisura
    surface.metallic *= finish.r;
    surface.occlusion = finish.g;
    surface.smoothness *= finish.a;
#endif
#if defined(_NORMALMAP)
    surface.normalTS = UnpackNormal(SAMPLE_TEXTURE2D(_BumpMap, sampler_BaseMap, input.uv));
#else
    surface.normalTS = half3(0.0, 0.0, 1.0);
#endif
#if defined(_NIGHT_MAP)
    surface.emission = SAMPLE_TEXTURE2D(_NightMap, sampler_BaseMap, input.uv).rgb * half(_UcsNight);
#endif
    return surface;
}

InputData ReadLight(Varyings input, half3 normalTS, half side)
{
    InputData light = (InputData)0;
    half3 normal = input.normalWS;
#if defined(_NORMALMAP)
    half3 bitangent = input.tangentWS.w * cross(input.normalWS, input.tangentWS.xyz);
    normal = TransformTangentToWorld(normalTS, half3x3(input.tangentWS.xyz, bitangent, input.normalWS));
#endif
    normal = NormalizeNormalPerPixel(normal);
    light.normalWS = normal * side;                        // a folha tem um triângulo só: o avesso é o mesmo, virado
    light.positionWS = input.positionWS;
    light.positionCS = input.positionCS;
    light.viewDirectionWS = GetWorldSpaceNormalizeViewDir(input.positionWS);
    light.shadowCoord = TransformWorldToShadowCoord(input.positionWS);
    light.fogCoord = input.fog;
#if defined(_ADDITIONAL_LIGHTS_VERTEX)
    light.vertexLighting = input.lamps;
#endif
    light.bakedGI = SampleSH(light.normalWS);
    light.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(input.positionCS);
    light.shadowMask = half4(1.0, 1.0, 1.0, 1.0);
    return light;
}

half4 SurfaceFragment(Varyings input, FRONT_FACE_TYPE face : FRONT_FACE_SEMANTIC) : SV_Target
{
    UNITY_SETUP_INSTANCE_ID(input);
    UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
    SurfaceData surface = ReadSurface(input);
    InputData light = ReadLight(input, surface.normalTS, IS_FRONT_VFACE(face, 1.0, -1.0));
#if defined(UCS_SIMPLE)
    half4 color = UniversalFragmentBlinnPhong(light, surface);
#else
    half4 color = UniversalFragmentPBR(light, surface);
#endif
    color.rgb = MixFog(color.rgb, light.fogCoord);
#if !defined(_SURFACE_TYPE_TRANSPARENT)
    color.a = 1.0;
#endif
    return color;
}

#endif
