// ARIA_DEV SimpleLife QA count route. One job, one device credential, no user text or tools.
import { createHash } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { spawn } from 'node:child_process';

const runtimeUrl = 'https://kooelfiycieuarlgjonz.supabase.co/functions/v1/aria-execution-runtime-v1';
const localUrl = 'http://127.0.0.1:18081';
const runtime = process.env.SL10_LLAMA_SERVER_PATH || 'D:\\Codexxx carpeta\\sl10-local-proof-1c41b8a8\\llama-server.exe';
const weights = process.env.SL10_MODEL_PATH || 'D:\\Programacion\\_Compartido\\Modelos\\Qwen3-1.7B-Q4_K_M.gguf';
const modelSha = 'd2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5';
const tokenPath = new URL('./device-token.txt', import.meta.url);
const labels = { tasks: 'tareas pendientes', goals: 'objetivos activos', areas: 'áreas de vida',
  projects: 'proyectos', habits: 'hábitos activos' };

async function hashFile(path) {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest('hex');
}

async function call(token, operation, body) {
  const response = await fetch(runtimeUrl, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-sl10-local-operation': operation,
      'x-sl10-device-token': token },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(10_000),
  });
  const result = await response.json().catch(() => null);
  if (!response.ok) throw Error(`runtime_${operation}_${response.status}_${result?.error ?? 'unknown'}`);
  return result;
}

async function modelReady(child) {
  let launchError = null;
  child.on('error', error => { launchError = error; });
  const deadline = Date.now() + 120_000;
  while (Date.now() < deadline) {
    if (launchError || child.exitCode !== null) throw Error('model_unavailable');
    try {
      const response = await fetch(`${localUrl}/health`, { signal: AbortSignal.timeout(1_000) });
      if (response.ok && (await response.json()).status === 'ok') return;
    } catch { /* model loading */ }
    await new Promise(resolve => setTimeout(resolve, 500));
  }
  throw Error('model_unavailable');
}

async function claimOne(token) {
  while (true) {
    const result = await call(token, 'device_claim', {});
    if (result.job) return result.job;
    await new Promise(resolve => setTimeout(resolve, 60_000));
  }
}

async function main() {
  const token = (await readFile(tokenPath, 'utf8')).trim();
  if (!/^[0-9a-f]{64}$/.test(token)) throw Error('invalid_device_token');
  if ((await hashFile(weights)) !== modelSha) throw Error('model_sha256_mismatch');
  const job = await claimOne(token);
  if (typeof job.id !== 'string' || !Number.isInteger(job.source_count) ||
      job.source_count < 0 || job.source_count > 100 || !Object.hasOwn(labels, job.scope))
    throw Error('invalid_job');
  const server = spawn(runtime, ['-m', weights, '--host', '127.0.0.1', '--port', '18081',
    '-c', '512', '-t', '2', '-np', '1', '-ngl', '0', '--no-webui'], {
    windowsHide: true, stdio: 'ignore', shell: false,
  });
  try {
    await modelReady(server);
    const label = labels[job.scope];
    const prompt = `<|im_start|>user\nDato autorizado: ${label}: ${job.source_count}. ¿Cuántos ${label} hay? Devuelve solamente el número del dato. /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n`;
    const response = await fetch(`${localUrl}/completion`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ prompt, temperature: 0, n_predict: 8, stream: false,
        grammar: 'root ::= "100" | [1-9] [0-9] | [0-9]' }),
      signal: AbortSignal.timeout(45_000),
    });
    if (!response.ok) throw Error('model_unavailable');
    const answer = (await response.json()).content;
    if (typeof answer !== 'string' || answer.length > 16) throw Error('model_unavailable');
    const result = await call(token, 'device_complete', {
      job_id: job.id, answer: answer.trim(), model_sha256: modelSha,
    });
    console.log(JSON.stringify({ job_id: job.id, status: result.status, accepted: result.accepted }));
    if (!result.accepted) console.warn('Model answer rejected by independent count validator');
  } catch (error) {
    try { await call(token, 'device_fail', { job_id: job.id,
      error_code: error?.message === 'model_unavailable' ? 'model_unavailable' : 'transport_error' }); }
    catch { /* completion or cancellation may already be terminal */ }
    throw error;
  } finally {
    server.kill();
  }
}

while (true) {
  try { await main(); }
  catch (error) {
    console.error(error?.message ?? String(error));
    if (/runtime_device_claim_401|invalid_device_token|model_sha256_mismatch/.test(error?.message ?? '')) break;
    await new Promise(resolve => setTimeout(resolve, 60_000));
  }
}

