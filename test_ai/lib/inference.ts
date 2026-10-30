import { spawn, type ChildProcessWithoutNullStreams } from "node:child_process";
import { existsSync } from "node:fs";
import path from "node:path";
import { createInterface } from "node:readline";
import { root } from "./catalog";

type Pending = { resolve: (value: unknown) => void; reject: (error: Error) => void; timer: NodeJS.Timeout };
class InferenceWorker {
  process: ChildProcessWithoutNullStreams;
  requests = new Map<string, Pending>();
  logs = "";
  constructor() {
    const local = path.join(process.cwd(), ".venv", process.platform === "win32" ? "Scripts/python.exe" : "bin/python");
    const python = process.env.CRYSENSE_PYTHON || (existsSync(local) ? local : "python");
    this.process = spawn(python, ["-u", path.join(process.cwd(), "python/worker.py")], {
      cwd: root, windowsHide: true, stdio: ["pipe", "pipe", "pipe"],
      env: { ...process.env, TF_CPP_MIN_LOG_LEVEL: "2", PYTHONIOENCODING: "utf-8", NUMBA_CACHE_DIR: path.join(process.cwd(), ".runtime-tmp/numba") },
    });
    this.process.stderr.on("data", chunk => { this.logs = (this.logs + chunk.toString()).slice(-2500); });
    createInterface({ input: this.process.stdout }).on("line", line => {
      let message;
      try { message = JSON.parse(line); } catch { return; }
      const pending = this.requests.get(message.id);
      if (!pending) return;
      clearTimeout(pending.timer);
      this.requests.delete(message.id);
      if (message.error) pending.reject(new Error(message.error));
      else pending.resolve(message.result);
    });
    const fail = () => {
      for (const pending of this.requests.values()) {
        clearTimeout(pending.timer);
        pending.reject(new Error(`Không khởi động được AI. Kiểm tra Python và python/requirements.txt. ${this.logs.slice(-700)}`));
      }
      this.requests.clear();
      if (globalThis.cryWorker === this) globalThis.cryWorker = undefined;
    };
    this.process.on("error", fail);
    this.process.on("exit", fail);
  }
  run(payload: Record<string, unknown>) {
    return new Promise<unknown>((resolve, reject) => {
      const id = crypto.randomUUID();
      const timer = setTimeout(() => {
        // Kill work before the upload is removed; a fresh worker is created on retry.
        this.process.kill();
        reject(new Error("AI xử lý quá thời gian 120 giây. Thử file ngắn hơn hoặc kiểm tra môi trường Python."));
      }, 120_000);
      this.requests.set(id, { resolve, reject, timer });
      this.process.stdin.write(JSON.stringify({ ...payload, id }) + "\n", error => {
        if (error) { clearTimeout(timer); this.requests.delete(id); reject(error); }
      });
    });
  }
}
declare global { var cryWorker: InferenceWorker | undefined; var cryBusy: boolean | undefined; }
export function runInference(payload: Record<string, unknown>) {
  globalThis.cryWorker ??= new InferenceWorker();
  return globalThis.cryWorker.run(payload);
}
