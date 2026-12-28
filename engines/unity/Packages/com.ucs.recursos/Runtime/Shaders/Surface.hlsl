#ifndef UCS_SURFACE_INCLUDED
#define UCS_SURFACE_INCLUDED

// Uma superfície do pacote: textura × cor do material e, onde a máscara manda (ou em tudo, sem máscara), × cor do vértice.
// É a mesma conta da base (`tools/export/surface_baker.gd`) e do material da Unreal.

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

TEXTURE2D(_BaseMap);
SAMPLER(sampler_BaseMap);               // um filtro só para todas: são as mesmas coordenadas e o mesmo tamanho
TEXTURE2D(_TintMask);
TEXTURE2D(_MetallicGlossMap);
TEXTURE2D(_BumpMap);
TEXTURE2D(_NightMap);

// Igual em todos os passes: é o que deixa a URP mandar os materiais de uma vez para a placa (SRP Batcher).
CBUFFER_START(UnityPerMaterial)
    float4 _BaseMap_ST;
    half4 _BaseColor;
    half _Metallic;
    half _Smoothness;
CBUFFER_END

float _UcsNight;                        // 0 de dia, 1 ou mais à noite: quem escreve é NightWindows

#endif
