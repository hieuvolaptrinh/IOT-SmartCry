import { mkdtemp, writeFile, rm } from "node:fs/promises";
import path from "node:path";
import { detectorRuns } from "@/lib/catalog";
import { runInference } from "@/lib/inference";
import { mkdir } from "node:fs/promises";

export async function POST(request: Request) {
  if (globalThis.cryBusy) return Response.json({ error: "AI đang xử lý một file khác. Vui lòng thử lại sau." }, { status: 429 });
  if (Number(request.headers.get("content-length")) > 21 * 1024 * 1024)
    return Response.json({ error: "File tối đa 20 MB." }, { status: 413 });
  globalThis.cryBusy = true;
  let folder: string | undefined;
  try {
    const data = await request.formData();
    const file = data.get("file");
    const detector = String(data.get("detector") || "transfer");
    const format = String(data.get("format") || "int8");
    const threshold = Number(data.get("threshold"));
    if (!(file instanceof File) || !file.size || file.size > 20 * 1024 * 1024)
      return Response.json({ error: "Chọn một file âm thanh từ 1 byte đến 20 MB." }, { status: 400 });
    if (!(detector in detectorRuns) || !["int8", "float32"].includes(format) || !Number.isFinite(threshold) || threshold < 0 || threshold > 1)
      return Response.json({ error: "Cấu hình phân tích không hợp lệ." }, { status: 400 });
    const tempRoot = path.join(process.cwd(), ".runtime-tmp");
    await mkdir(tempRoot, { recursive: true });
    folder = await mkdtemp(path.join(tempRoot, "audio-"));
    const audioPath = path.join(folder, "input.audio");
    await writeFile(audioPath, Buffer.from(await file.arrayBuffer()));
    const result = await runInference({ path: audioPath, detector, format, threshold, filename: file.name });
    return Response.json(result, { headers: { "Cache-Control": "no-store" } });
  } catch (error) {
    return Response.json({ error: error instanceof Error ? error.message : "Không phân tích được âm thanh." }, { status: 422 });
  } finally {
    if (folder) await rm(folder, { recursive: true, force: true });
    globalThis.cryBusy = false;
  }
}
