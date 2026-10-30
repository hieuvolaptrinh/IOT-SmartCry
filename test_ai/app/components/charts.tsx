"use client";
import type { Analysis } from "@/lib/types";

export function Waveform({ data }: { data: Analysis }) {
  const max = Math.max(.001, data.audio.peak);
  return <div className="plot"><svg viewBox="0 0 800 124" role="img" aria-label="Biên độ âm thanh theo thời gian">
    {[.25,.5,.75].map(y=><line key={y} x1="0" x2="800" y1={y*124} y2={y*124} className="grid-line"/>)}
    {data.waveform.map(([low, high], i)=><line key={i} x1={i/data.waveform.length*800} x2={i/data.waveform.length*800} y1={62-high/max*54} y2={62-low/max*54} stroke="#168b79" strokeWidth="2"/>)}
  </svg><div className="axis"><span>0 giây</span><span>{data.audio.duration.toFixed(2)} giây · biên độ chuẩn hóa theo peak</span></div></div>;
}

export function DetectionChart({ data }: { data: Analysis }) {
  const count = data.windows.length;
  return <div className="plot"><svg viewBox="0 0 800 170" role="img" aria-label="Điểm tiếng khóc từng cửa sổ một giây và ngưỡng quyết định">
    {[0,.5,1].map(v=><g key={v}><line x1="30" x2="795" y1={140-v*120} y2={140-v*120} className="grid-line"/><text x="0" y={144-v*120}>{v}</text></g>)}
    {data.windows.map((w,i)=><rect key={i} x={33+i/count*762} y={140-w.score*120} width={Math.max(2,762/count-5)} height={Math.max(1,w.score*120)} rx="3" fill={w.cry?"#168b79":"#c7d7d4"}><title>{w.start}–{w.end.toFixed(2)}s: {w.score.toFixed(4)}</title></rect>)}
    <line x1="30" x2="795" y1={140-data.threshold*120} y2={140-data.threshold*120} stroke="#c48830" strokeWidth="2" strokeDasharray="6 4"/>
    <text x="34" y="163">0s</text><text x="750" y="163">{data.audio.duration.toFixed(1)}s</text>
  </svg><div className="axis"><span><i className="dot green"/> Có khóc <i className="dot gray"/> Dưới ngưỡng</span><span>Ngưỡng {data.threshold.toFixed(4)}</span></div></div>;
}

export function Spectrogram({ data }: { data: Analysis }) {
  const rows = data.spectrogram.length, cols = data.spectrogram[0]?.length || 1;
  return <div className="plot"><svg className="spectrogram" viewBox="0 0 800 140" role="img" aria-label="Phổ log-mel của file âm thanh">
    {data.spectrogram.flatMap((row,r)=>row.map((v,c)=>{
      const intensity = Math.max(0,Math.min(1,(v+80)/80));
      return <rect key={`${r}-${c}`} x={c/cols*800} y={(rows-r-1)/rows*140} width={800/cols+.3} height={140/rows+.3} fill={`hsl(${245-intensity*205} ${45+intensity*35}% ${12+intensity*58}%)`}/>;
    }))}
  </svg><div className="axis"><span>0–8 kHz · 48 dải mel</span><span>−80 → 0 dB tương đối · chỉ để quan sát</span></div></div>;
}

export function Confusion({ matrix, labels }: { matrix: number[][]; labels: string[] }) {
  const max = Math.max(1,...matrix.flat());
  return <div className="matrix-wrap"><table className="matrix"><caption>Hàng: nhãn thật · Cột: dự đoán</caption><thead><tr><th scope="col">Thật ↓ / Đoán →</th>{labels.map(l=><th key={l} scope="col">{l}</th>)}</tr></thead><tbody>{matrix.map((row,i)=><tr key={i}><th scope="row">{labels[i]}</th>{row.map((v,j)=><td key={j} style={{ background:`rgba(22,139,121,${.04+v/max*.23})` }}>{v}</td>)}</tr>)}</tbody></table></div>;
}
