import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "CrySense Lab · Thử nghiệm phân tích tiếng khóc",
  description: "Phân tích âm thanh bằng model CrySense TFLite và xem đầy đủ thông số thử nghiệm.",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html
      lang="vi"
    >
      <body>{children}</body>
    </html>
  );
}
