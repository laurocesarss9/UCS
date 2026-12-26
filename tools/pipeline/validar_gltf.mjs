// Passa cada .glb pelo validador oficial da Khronos e escreve o resultado em JSON, um objeto por linha.
//   node tools/pipeline/validar_gltf.mjs <pasta do ambiente> <arquivo.glb> [...]
// O pacote fica no ambiente do pipeline (`ucs instalar-pipeline`), fora do repositório: por isso a pasta vem por argumento.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { join, resolve } from "node:path";

const [ambiente, ...arquivos] = process.argv.slice(2);
if (!ambiente || arquivos.length === 0) {
  console.error("uso: validar_gltf.mjs <pasta do ambiente> <arquivo.glb> [...]");
  process.exit(2);
}
const validador = createRequire(join(resolve(ambiente), "package.json"))("gltf-validator");

let reprovados = 0;
for (const arquivo of arquivos) {
  const saida = { arquivo, erros: 0, avisos: 0, mensagens: [] };
  try {
    const r = await validador.validateBytes(new Uint8Array(readFileSync(arquivo)), { uri: arquivo, maxIssues: 200 });
    saida.erros = r.issues.numErrors;
    saida.avisos = r.issues.numWarnings;
    const vistos = new Map();
    for (const m of r.issues.messages) {
      if (m.severity > 1) continue; // 0 erro, 1 aviso; o resto é informação
      const chave = `${m.severity} ${m.code}`;
      vistos.set(chave, { ...(vistos.get(chave) ?? { gravidade: m.severity, codigo: m.code, texto: m.message, onde: m.pointer, vezes: 0 }) });
      vistos.get(chave).vezes += 1;
    }
    saida.mensagens = [...vistos.values()];
    const i = r.info ?? {};
    saida.triangulos = i.totalTriangleCount ?? 0;
    saida.vertices = i.totalVertexCount ?? 0;
    saida.materiais = i.materialCount ?? 0;
    saida.animacoes = i.animationCount ?? 0;
    saida.gerador = i.generator ?? "";
  } catch (e) {
    saida.erros = 1;
    saida.mensagens = [{ gravidade: 0, codigo: "NAO_ABRIU", texto: String(e), onde: "", vezes: 1 }];
  }
  if (saida.erros > 0) reprovados += 1;
  console.log(JSON.stringify(saida));
}
process.exit(reprovados > 0 ? 1 : 0);
