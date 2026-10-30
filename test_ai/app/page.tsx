"use client";

import { useEffect, useRef, useState } from "react";
import type { Catalog } from "@/lib/catalog";
import type { Analysis, Sample } from "@/lib/types";
import { Confusion, DetectionChart, Spectrogram, Waveform } from "./components/charts";

const labels: Record<string,string> = { belly_pain:"Đau bụng", hungry:"Đói", lonely_scared:"Cô đơn / sợ", tired_discomfort:"Mệt / khó chịu", cry:"Tiếng khóc", non_cry:"Âm thanh khác" };
const pct = (n: number | undefined) => n === undefined ? "—" : `${(n*100).toFixed(1)}%`;
const num = (n: number) => n.toLocaleString("vi-VN");
function download(content: string, filename: string, type: string) {
  const url=URL.createObjectURL(new Blob([content],{type}));
  const a=document.createElement("a"); a.href=url; a.download=filename; a.click();
  setTimeout(()=>URL.revokeObjectURL(url),1000);
}
function Stat({ label, value, sub }: { label: string; value: string; sub?: string }) {
  return <div className="stat"><span>{label}</span><strong>{value}</strong>{sub&&<small>{sub}</small>}</div>;
}

export default function Home() {
  const [catalog,setCatalog]=useState<Catalog|null>(null);
  const [samples,setSamples]=useState<Sample[]>([]);
  const [detector,setDetector]=useState("transfer");
  const [format,setFormat]=useState("int8");
  const [threshold,setThreshold]=useState(.60546875);
  const [file,setFile]=useState<File|null>(null);
  const [url,setUrl]=useState("");
  const [sampleLabel,setSampleLabel]=useState("");
  const [result,setResult]=useState<Analysis|null>(null);
  const [error,setError]=useState("");
  const [busy,setBusy]=useState(false);
  const [loadingSample,setLoadingSample]=useState(false);
  const [tab,setTab]=useState("analyze");
  const [recording,setRecording]=useState(false);
  const [seconds,setSeconds]=useState(0);
  const [selectedWindow,setSelectedWindow]=useState(0);
  const recorder=useRef<MediaRecorder|null>(null);
  const stream=useRef<MediaStream|null>(null);
  const timer=useRef<ReturnType<typeof setInterval>|null>(null);
  const abort=useRef<AbortController|null>(null);
  const alive=useRef(true);
  const chosen=catalog?.detectors.find(d=>d.id===detector);
  const locked=busy||recording||loadingSample;
  const stale=!!result&&(result.detector_id!==detector||result.format!==format||result.threshold!==threshold);

  useEffect(()=>{
    alive.current=true;
    const controller=new AbortController();
    Promise.all([fetch("/api/models",{signal:controller.signal}),fetch("/api/samples",{signal:controller.signal})])
      .then(async([a,b])=>{const data=await a.json(); if(!a.ok)throw new Error(data.error); setCatalog(data);setSamples(await b.json());})
      .catch(e=>{if(e.name!=="AbortError")setError(e.message);});
    return ()=>{alive.current=false;controller.abort();abort.current?.abort(); if(timer.current)clearInterval(timer.current); if(recorder.current?.state==="recording")recorder.current.stop(); stream.current?.getTracks().forEach(t=>t.stop());};
  },[]);
  useEffect(()=>{ if(!file){setUrl("");return;} const next=URL.createObjectURL(file);setUrl(next);return()=>URL.revokeObjectURL(next); },[file]);

  function choose(next: File, label="") {
    if(next.size>20*1024*1024){setError("File tối đa 20 MB.");return;}
    setFile(next);setSampleLabel(label);setResult(null);setSelectedWindow(0);setError("");
  }
  async function useSample(sample: Sample) {
    setLoadingSample(true);setError("");
    try {const response=await fetch(`/api/samples?id=${sample.id}`);if(!response.ok)throw new Error("Không tải được file mẫu.");choose(new File([await response.blob()],sample.filename),labels[sample.label]||sample.label);}
    catch(e){setError((e as Error).message);}finally{setLoadingSample(false);}
  }
  async function startRecording() {
    setError("");
    try {
      if(!navigator.mediaDevices?.getUserMedia||typeof MediaRecorder==="undefined")throw new Error("Trình duyệt chưa hỗ trợ thu mic. Dùng Chrome/Edge trên localhost hoặc HTTPS.");
      stream.current=await navigator.mediaDevices.getUserMedia({audio:true});
      const mime=["audio/webm;codecs=opus","audio/mp4","audio/ogg;codecs=opus"].find(t=>MediaRecorder.isTypeSupported(t));
      const rec=new MediaRecorder(stream.current,mime?{mimeType:mime}:undefined);
      recorder.current=rec;const chunks:BlobPart[]=[];
      rec.ondataavailable=e=>{if(e.data.size)chunks.push(e.data);};
      rec.onstop=()=>{
        stream.current?.getTracks().forEach(t=>t.stop());if(timer.current)clearInterval(timer.current);
        if(!alive.current)return;
        setRecording(false);
        const type=rec.mimeType;const ext=type.includes("mp4")?"m4a":type.includes("ogg")?"ogg":"webm";
        choose(new File(chunks,`mic-${Date.now()}.${ext}`,{type}));
      };
      rec.start();setSeconds(0);setRecording(true);let elapsed=0;
      timer.current=setInterval(()=>{elapsed++;setSeconds(elapsed);if(elapsed>=60&&rec.state==="recording")rec.stop();},1000);
    } catch(e){stream.current?.getTracks().forEach(t=>t.stop());setError((e as Error).message);}
  }
  async function analyze() {
    if(!file||!chosen)return;
    setBusy(true);setError("");setResult(null);setSelectedWindow(0);
    abort.current=new AbortController();
    try {
      const body=new FormData();body.set("file",file);body.set("detector",detector);body.set("format",format);body.set("threshold",String(threshold));
      const response=await fetch("/api/analyze",{method:"POST",body,signal:abort.current.signal});
      const data=await response.json();if(!response.ok)throw new Error(data.error||"Không phân tích được âm thanh.");setResult(data);
    } catch(e){if((e as Error).name!=="AbortError")setError((e as Error).message);}finally{if(alive.current)setBusy(false);}
  }
  const selected=result?.windows[selectedWindow];
  const metrics=chosen?.metrics.test[format];
  const emotionMetrics=catalog?.emotion.metrics.test[format==="int8"?"student_int8":"student_tflite_float32"];

  return <div className="app-shell">
    <header className="topbar"><a className="brand" href="/"><span className="brand-icon">c<span>⌁</span></span>CrySense<span className="brand-lab">/ lab</span></a><div className="top-right"><span className="status-dot"/>{catalog?"Local inference":"Đang kết nối"}<span className="version">DEMO 01</span></div></header>
    <main>
      <div className="intro"><div><p className="eyebrow">AUDIO INTELLIGENCE WORKSPACE</p><h1>Lắng nghe. Phân tích. Hiểu hơn.</h1><p>Không gian thử nghiệm tiếng khóc với model AI của CrySense.</p></div><span className="pill">TFLite · chạy trên máy của bạn</span></div>
      <nav className="tabs" aria-label="Khu vực demo"><button className={tab==="analyze"?"active":""} onClick={()=>setTab("analyze")}>01 <span>Phân tích âm thanh</span></button><button className={tab==="models"?"active":""} onClick={()=>setTab("models")}>02 <span>Thông số & đánh giá model</span></button></nav>
      {error&&<div className="error" role="alert">{error}<button onClick={()=>setError("")} aria-label="Đóng thông báo">×</button></div>}

      {tab==="analyze"?<div className="workspace">
        <aside className="input-column">
          <section className="panel"><div className="panel-title"><h2>Âm thanh đầu vào</h2><span className="step">01</span></div>
            <label className={`dropzone ${locked?"disabled":""}`} onDragOver={e=>e.preventDefault()} onDrop={e=>{e.preventDefault();if(!locked&&e.dataTransfer.files[0])choose(e.dataTransfer.files[0]);}}>
              <input aria-label="Chọn file âm thanh" type="file" accept="audio/*,.wav,.mp3,.flac,.ogg,.m4a,.webm" disabled={locked} onChange={e=>{if(e.target.files?.[0])choose(e.target.files[0]);e.target.value="";}}/>
              <span className="upload-icon">↥</span><strong>{file?file.name:"Thả file âm thanh vào đây"}</strong><span>hoặc bấm để chọn file</span><small>WAV, MP3, FLAC, OGG, M4A · tối đa 60s / 20 MB</small>
            </label>
            <div className="separator"><span>HOẶC</span></div>
            <button className={`record-button ${recording?"is-recording":""}`} disabled={busy||loadingSample} onClick={()=>recording?recorder.current?.stop():startRecording()}><span className="record-dot"/>{recording?`Dừng thu · ${seconds}s / 60s`:"Thu âm bằng microphone"}</button>
            {url&&<div className="audio-preview"><audio controls src={url} preload="metadata"/>{sampleLabel&&<small>Nhãn bộ dữ liệu: <b>{sampleLabel}</b> · tập test</small>}</div>}
            <div className="samples"><h3>Thử với âm thanh có sẵn</h3><div>{samples.map(s=><button disabled={locked} key={s.id} onClick={()=>useSample(s)}>{labels[s.label]||s.title}<span>↗</span></button>)}</div><small>Mẫu từ tập test, không phải dữ liệu thu độc lập.</small></div>
          </section>
          <section className="panel"><div className="panel-title"><h2>Cấu hình phân tích</h2><span className="step">02</span></div>
            <label className="field">Model phát hiện tiếng khóc<select value={detector} disabled={locked||!catalog} onChange={e=>{setDetector(e.target.value);setThreshold(catalog?.detectors.find(d=>d.id===e.target.value)?.config.threshold??.5);}}>{catalog?.detectors.map(d=><option key={d.id} value={d.id}>{d.name}</option>)}</select></label>
            <label className="field">Định dạng chạy<select value={format} disabled={locked} onChange={e=>setFormat(e.target.value)}><option value="int8">INT8 · mô hình lượng tử hóa</option><option value="float32">Float32 · mô hình số thực</option></select></label>
            <div className="threshold-label"><label htmlFor="threshold">Ngưỡng tiếng khóc</label><strong>{threshold.toFixed(4)}</strong></div>
            <input id="threshold" type="range" min="0" max="1" step="0.001" value={threshold} disabled={locked} onChange={e=>setThreshold(Number(e.target.value))}/>
            <div className="range-label"><span>Nhạy hơn</span><button disabled={locked||!chosen} onClick={()=>setThreshold(chosen?.config.threshold??.5)}>Khôi phục {chosen?.config.threshold.toFixed(4)}</button><span>Chặt hơn</span></div>
            <p className="muted small">Điểm ≥ ngưỡng → có khóc. Đổi ngưỡng để thử độ nhạy; số liệu đánh giá ở tab 02 dùng ngưỡng gốc.</p>
            <button className="primary" disabled={!file||locked||!catalog} onClick={analyze}>{busy?<><span className="spinner"/>Đang chạy model…</>:<>Phân tích âm thanh <span>→</span></>}</button>
            {busy&&<p className="muted small" role="status">Lần đầu có thể cần thời gian nạp TensorFlow và khởi tạo DSP.</p>}
          </section>
          <p className="privacy"><span>⌂</span> Âm thanh xử lý trên máy chạy website. File tải lên được xóa sau phiên phân tích.</p>
        </aside>
        <div className="results-column">
          {!result?<section className="empty-state panel" aria-live="polite"><div className={`empty-orbit ${busy?"working":""}`}><span>⌁</span></div><p className="eyebrow">{busy?"ĐANG LẮNG NGHE":"SẴN SÀNG PHÂN TÍCH"}</p><h2>{busy?"AI đang đọc tín hiệu âm thanh":"Mỗi âm thanh đều có một tín hiệu"}</h2><p>{busy?"Giải mã → chuẩn hóa 16 kHz → trích xuất đặc trưng → TFLite":"Chọn một file, thu âm hoặc dùng mẫu bên trái để bắt đầu."}</p><div className="empty-features"><span>01 · Dạng sóng & phổ âm</span><span>02 · Phát hiện tiếng khóc</span><span>03 · Phân loại 4 nhóm</span></div><small>Kết quả được tính từ model thật, không mô phỏng.</small></section>:<>
            {stale&&<div className="notice">Cấu hình đã thay đổi. Bấm “Phân tích âm thanh” để chạy lại; kết quả dưới đây thuộc lần chạy trước.</div>}
            <section className="panel summary-panel"><div className="panel-title"><h2>Kết quả phân tích</h2><span className="pill mini">{result.format.toUpperCase()} · {result.summary.total_windows} cửa sổ</span></div><div className="verdict"><span className={`verdict-icon ${result.summary.cry?"positive":""}`}>{result.summary.cry?"⌁":"✓"}</span><div><p className="eyebrow">PHÁT HIỆN ÂM THANH</p><h2>{result.summary.cry?"Có tín hiệu tiếng khóc":"Chưa phát hiện tiếng khóc"}</h2><p>{result.summary.cry_windows}/{result.summary.total_windows} cửa sổ vượt ngưỡng {result.threshold.toFixed(4)}</p></div></div><div className="stats-row"><Stat label="Điểm khóc cao nhất" value={pct(result.summary.max_score)} sub="Điểm sigmoid, chưa hiệu chuẩn"/><Stat label="Thời gian có khóc" value={`${result.summary.cry_seconds.toFixed(2)}s`} sub={`trên ${result.audio.duration.toFixed(2)}s âm thanh`}/><Stat label="Suy luận mỗi cửa sổ" value={`${result.timing.mean_inference_ms.toFixed(2)} ms`} sub="TFLite trên CPU máy demo"/></div></section>
            <section className="panel"><div className="panel-title"><h2>Tín hiệu & diễn biến</h2><span className="muted small">16 kHz · mono</span></div><h3>Dạng sóng</h3><Waveform data={result}/><h3>Điểm tiếng khóc theo thời gian</h3><DetectionChart data={result}/><h3>Phổ log-mel</h3><Spectrogram data={result}/></section>
            <section className="panel"><div className="panel-title"><h2>Phân loại nhóm tiếng khóc</h2><span className="pill mini">MFCC · 5 giây</span></div>{result.summary.emotion_scores?<><p className="reason-lead">Nhóm có điểm cao nhất: <strong>{labels[result.summary.emotion_class!]}</strong></p><div className="probabilities">{Object.entries(result.summary.emotion_scores).sort((a,b)=>b[1]-a[1]).map(([key,value])=><div className="probability" key={key}><span>{labels[key]}</span><div><i style={{width:`${value*100}%`}}/></div><strong>{pct(value)}</strong></div>)}</div><p className="muted small">Trung bình softmax trên {result.emotions.length} cửa sổ có phát hiện khóc. Đây là nhãn mô hình gợi ý, không xác định nguyên nhân hay chẩn đoán.</p><details><summary>Chi tiết từng cửa sổ phân loại</summary><div className="table-scroll"><table><thead><tr><th>Thời gian</th><th>Nhóm cao nhất</th>{Object.keys(labels).slice(0,4).map(c=><th key={c}>{labels[c]}</th>)}</tr></thead><tbody>{result.emotions.map((e,i)=><tr key={i}><td>{e.start}–{e.end.toFixed(2)}s{e.padded_samples>0?" *":""}</td><td>{labels[e.class]}</td>{Object.values(e.scores).map((v,j)=><td key={j}>{pct(v)}</td>)}</tr>)}</tbody></table></div><small>* Cửa sổ ngắn được đệm zero đến 5 giây.</small></details></>:<p className="muted">Không chạy phân loại 4 nhóm vì không có cửa sổ nào được detector nhận là tiếng khóc.</p>}</section>
            <section className="panel"><div className="panel-title"><h2>Thông số file & hiệu năng</h2><button className="text-button" onClick={()=>download(JSON.stringify(result,null,2),"crysense-analysis.json","application/json")}>Xuất JSON ↗</button></div><dl className="info-grid"><div><dt>Tần số lấy mẫu gốc</dt><dd>{num(result.audio.source_sample_rate)} Hz</dd></div><div><dt>Số kênh gốc</dt><dd>{result.audio.source_channels}</dd></div><div><dt>Số mẫu sau chuẩn hóa</dt><dd>{num(result.audio.samples)}</dd></div><div><dt>RMS</dt><dd>{result.audio.rms.toFixed(5)} · {result.audio.rms_dbfs.toFixed(1)} dBFS</dd></div><div><dt>Peak</dt><dd>{result.audio.peak.toFixed(5)}</dd></div><div><dt>Tỷ lệ sát biên clipping</dt><dd>{pct(result.audio.clipping_ratio)}</dd></div><div><dt>Zero crossing rate</dt><dd>{result.audio.zero_crossing_rate.toFixed(5)}</dd></div><div><dt>Trọng tâm phổ</dt><dd>{result.audio.spectral_centroid_hz.toFixed(1)} Hz</dd></div><div><dt>Giải mã & resample</dt><dd>{result.timing.decode_ms.toFixed(1)} ms</dd></div><div><dt>Tổng xử lý</dt><dd>{result.timing.total_ms.toFixed(1)} ms</dd></div></dl><p className="muted small">dBFS là mức tín hiệu số, không phải mức âm thanh dBA ngoài thực tế. Tổng thời gian gồm DSP và khởi tạo khi model chưa được nạp.</p></section>
            <section className="panel"><div className="panel-title"><h2>Chi tiết detector theo cửa sổ</h2><button className="text-button" onClick={()=>{const keys=Object.keys(result.windows[0]) as (keyof Analysis["windows"][number])[];download([keys.join(","),...result.windows.map(w=>keys.map(k=>String(w[k])).join(","))].join("\n"),"crysense-windows.csv","text/csv;charset=utf-8");}}>Xuất CSV ↗</button></div><div className="table-scroll window-table"><table><thead><tr><th>Cửa sổ</th><th>Điểm khóc</th><th>Kết quả</th><th>DSP</th><th>TFLite</th></tr></thead><tbody>{result.windows.map((w,i)=><tr className={selectedWindow===i?"selected-row":""} key={i}><td><button onClick={()=>setSelectedWindow(i)}>{w.start}–{w.end.toFixed(2)}s {w.padded_samples?"*":""}</button></td><td>{w.score.toFixed(4)}</td><td><span className={w.cry?"tag positive":"tag"}>{w.cry?"Có khóc":"Khác"}</span></td><td>{w.frontend_ms.toFixed(2)} ms</td><td>{w.inference_ms.toFixed(2)} ms</td></tr>)}</tbody></table></div>{selected&&<p className="muted small">Cửa sổ {selectedWindow+1} · đặc trưng min {selected.feature_min.toFixed(3)} / max {selected.feature_max.toFixed(3)} / mean {selected.feature_mean.toFixed(3)} / std {selected.feature_std.toFixed(3)} · lượng tử hóa vượt miền {pct(selected.input_saturation)} · đệm {selected.padded_samples} mẫu.</p>}<details><summary>Hợp đồng đầu vào & lưu ý diễn giải</summary>{result.notes.map(n=><p className="small" key={n}>{n}</p>)}<pre>{JSON.stringify(result.models,null,2)}</pre></details></section>
          </>}
          <div className="demo-note"><span>i</span><p><strong>Dành cho demo và nghiên cứu.</strong> Kết quả hỗ trợ tham khảo, không thay thế đánh giá chuyên môn. Detector hiện chưa đạt toàn bộ tiêu chí validation của dự án.</p></div>
        </div>
      </div>:<div className="model-view">
        <div className="model-heading"><div><h2>Đánh giá minh bạch, từ artifact thật.</h2><p>Số liệu tập test sau khi chọn model trên validation. Không phải độ chính xác của file vừa tải lên.</p></div><div className="model-selects"><select aria-label="Chọn detector để xem báo cáo" value={detector} disabled={locked} onChange={e=>{setDetector(e.target.value);setThreshold(catalog?.detectors.find(d=>d.id===e.target.value)?.config.threshold??.5);}}>{catalog?.detectors.map(d=><option key={d.id} value={d.id}>{d.name}</option>)}</select><select aria-label="Định dạng báo cáo" value={format} disabled={locked} onChange={e=>setFormat(e.target.value)}><option value="int8">INT8</option><option value="float32">Float32</option></select></div></div>
        {chosen&&metrics&&<>
          <section className="panel"><div className="panel-title"><div><p className="eyebrow">MODEL 01 · CRY DETECTOR</p><h2>{chosen.name}</h2></div><span className="pill warning">Chưa đạt validation gate</span></div><div className="stats-row five"><Stat label="Accuracy" value={pct(metrics.accuracy)}/><Stat label="Precision" value={pct(metrics.precision)}/><Stat label="Recall" value={pct(metrics.recall)}/><Stat label="F1 score" value={pct(metrics.f1)}/><Stat label="False positive rate" value={pct(metrics.false_positive_rate)}/></div><div className="model-two"><div><Confusion matrix={metrics.confusion_matrix} labels={["Khác","Khóc"]}/><p className="muted small">67 file test · 38 non-cry / 29 cry. Đánh giá trên cửa sổ giữa file theo pipeline huấn luyện; demo quét toàn bộ file nên kết quả có thể khác.</p></div><dl className="info-grid"><div><dt>Tham số</dt><dd>{num(chosen.metrics.selected.params)}</dd></div><div><dt>Model {format}</dt><dd>{((chosen.sizes.find(s=>s.file.includes(format))?.bytes??0)/1024).toFixed(1)} KiB</dd></div><div><dt>Input</dt><dd>{chosen.config.input_shape.join(" × ")}</dd></div><div><dt>DSP</dt><dd>{chosen.config.feature}</dd></div><div><dt>Cửa sổ / sample rate</dt><dd>{chosen.config.duration_seconds}s / {chosen.config.sample_rate} Hz</dd></div><div><dt>Ngưỡng báo cáo</dt><dd>{metrics.threshold.toFixed(6)}</dd></div><div><dt>ROC AUC / PR AUC</dt><dd>{metrics.roc_auc.toFixed(4)} / {metrics.pr_auc.toFixed(4)}</dd></div><div><dt>Balanced accuracy</dt><dd>{pct(metrics.balanced_accuracy)}</dd></div></dl></div><div className="notice">Recall và tỷ lệ báo nhầm chưa đồng thời đạt yêu cầu vận hành. Tập test còn thiếu mẫu silence và baby laugh; FPR theo cửa sổ không phải số báo động giả mỗi giờ.</div><details><summary>Xem cấu hình, toàn bộ metrics, khoảng tin cậy & trạng thái</summary><pre>{JSON.stringify({run:chosen.run,data:chosen.data,config:chosen.config,metrics:chosen.metrics,deployment:chosen.deployment},null,2)}</pre></details></section>
          {catalog&&emotionMetrics&&<section className="panel"><div className="panel-title"><div><p className="eyebrow">MODEL 02 · CRY GROUP CLASSIFIER</p><h2>DS-CNN · Phân loại 4 nhóm</h2></div><span className="pill">Đạt gate · chưa xác thực phần cứng</span></div><div className="stats-row"><Stat label="Accuracy" value={pct(emotionMetrics.accuracy)} sub="125 file test"/><Stat label="Macro F1" value={pct(emotionMetrics.macro_f1)} sub="Trung bình đều 4 nhóm"/><Stat label="Balanced accuracy" value={pct(emotionMetrics.balanced_accuracy)} sub="Trung bình recall từng nhóm"/></div><div className="model-two"><Confusion matrix={emotionMetrics.confusion_matrix} labels={["Đau bụng","Đói","Cô đơn/sợ","Mệt/khó chịu"]}/><dl className="info-grid"><div><dt>Tham số</dt><dd>{num(catalog.emotion.metrics.selected.params)}</dd></div><div><dt>Input MFCC</dt><dd>20 × 309 × 1</dd></div><div><dt>Cửa sổ</dt><dd>5 giây · 16 kHz</dd></div><div><dt>Số file sạch</dt><dd>619 / 1593</dd></div><div><dt>Train / Validation / Test</dt><dd>370 / 124 / 125</dd></div><div><dt>Model {format}</dt><dd>{((catalog.emotion.sizes.find(s=>s.file.includes(format))?.bytes??0)/1024).toFixed(1)} KiB</dd></div></dl></div><div className="table-scroll"><table><thead><tr><th>Nhóm</th><th>Precision</th><th>Recall</th><th>F1</th><th>Số mẫu test</th></tr></thead><tbody>{catalog.emotion.config.classes.map((c:string)=>{const m=emotionMetrics.classification_report[c];return <tr key={c}><td>{labels[c]}</td><td>{pct(m.precision)}</td><td>{pct(m.recall)}</td><td>{pct(m["f1-score"])}</td><td>{m.support}</td></tr>;})}</tbody></table></div><p className="muted small">Tập dữ liệu lệch về nhãn đói. Recall của nhóm cô đơn/sợ và mệt/khó chịu còn thấp; nên xem cả macro F1 và số mẫu mỗi lớp.</p><details><summary>Xem toàn bộ cấu hình, metrics & trạng thái xuất model</summary><pre>{JSON.stringify(catalog.emotion,null,2)}</pre></details></section>}
          <section className="panel"><h2>So sánh phiên bản xuất</h2><p className="muted">Cùng tập test và ngưỡng gốc của detector đang chọn.</p><div className="table-scroll"><table><thead><tr><th>Model</th><th>Định dạng</th><th>Accuracy</th><th>F1 / Macro F1</th><th>Recall / Balanced acc.</th></tr></thead><tbody>{["int8","float32"].map(f=><tr key={f}><td>{chosen.name}</td><td>{f}</td><td>{pct(chosen.metrics.test[f].accuracy)}</td><td>{pct(chosen.metrics.test[f].f1)}</td><td>{pct(chosen.metrics.test[f].recall)}</td></tr>)}{catalog&&["student_int8","student_tflite_float32"].map(f=><tr key={f}><td>Phân loại 4 nhóm</td><td>{f.includes("int8")?"int8":"float32"}</td><td>{pct(catalog.emotion.metrics.test[f].accuracy)}</td><td>{pct(catalog.emotion.metrics.test[f].macro_f1)}</td><td>{pct(catalog.emotion.metrics.test[f].balanced_accuracy)}</td></tr>)}</tbody></table></div></section>
        </>}
      </div>}
      <footer><span>CrySense Lab</span><span>Âm thanh → DSP → TFLite → Thông tin tham khảo</span><span>Research demo / 2026</span></footer>
    </main>
  </div>;
}
