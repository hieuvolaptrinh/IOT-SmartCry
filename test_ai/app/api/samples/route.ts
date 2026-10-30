import { readFile } from "node:fs/promises";
import path from "node:path";
import samples from "@/lib/samples.json";
import { root } from "@/lib/catalog";

export async function GET(request: Request) {
  const id = new URL(request.url).searchParams.get("id");
  if (!id) return Response.json(samples.map(({ id, title, label, split, path: file }) => ({ id, title, label, split, filename: path.basename(file) })));
  const sample = samples.find(sample => sample.id === id);
  if (!sample) return Response.json({ error: "Không tìm thấy mẫu." }, { status: 404 });
  try {
    const bytes = await readFile(path.join(root, sample.path));
    const ext = path.extname(sample.path);
    return new Response(bytes, { headers: {
      "Content-Type": ext === ".wav" ? "audio/wav" : ext === ".ogg" ? "audio/ogg" : "application/octet-stream",
      "Cache-Control": "no-store",
    } });
  } catch { return Response.json({ error: "File mẫu không có trên máy này." }, { status: 404 }); }
}
