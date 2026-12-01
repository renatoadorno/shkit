// Confere se o parser nativo do Node (util.parseEnv, mesma sintaxe do pacote dotenv)
// lê KEY do arquivo com o valor esperado. Sai com 1 e mostra a diferença se não ler.
// Uso: node parse_env.mjs <arquivo> <KEY> <esperado>
import { readFileSync } from "node:fs";
import { parseEnv } from "node:util";

const [file, key, expected] = process.argv.slice(2);
const got = parseEnv(readFileSync(file, "utf8"))[key];
if (got !== expected) {
  console.error(`${key}: esperado ${JSON.stringify(expected)}, obtido ${JSON.stringify(got)}`);
  process.exit(1);
}
