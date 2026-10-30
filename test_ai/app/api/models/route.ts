import { getCatalog } from "@/lib/catalog";

export async function GET() {
  try { return Response.json(await getCatalog(), { headers: { "Cache-Control": "no-store" } }); }
  catch { return Response.json({ error: "Không tìm thấy bộ model và báo cáo. Chạy website trong thư mục test_ai của repository CrySense." }, { status: 503 }); }
}
