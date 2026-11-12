from pathlib import Path
import json, re, math
from PIL import Image, ImageDraw, ImageFont
from docx import Document
from docx.shared import Cm, Pt
from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

ROOT=Path(__file__).resolve().parents[2]
WORK=Path(__file__).resolve().parent
OUT=ROOT/'output/CrySense_Bao_cao_Phu_luc_3_Ket_qua_kiem_chung.docx'
SOURCE=ROOT/'output/CrySense_Bao_cao_Phu_luc_3_1tr5.docx'
DROOT=ROOT/'baby-cry-dection/output_v4_transfer/20261030T051258_000545Z'
EROOT=ROOT/'baby-emotion/output_v3_4class/20261029T173658_011411Z'
det=json.loads((DROOT/'metrics.json').read_text(encoding='utf-8'))['test']['int8']
emo=json.loads((EROOT/'metrics.json').read_text(encoding='utf-8'))['test']['student_int8']
doc=Document(SOURCE)
FONT='C:/Windows/Fonts/times.ttf'
BOLD='C:/Windows/Fonts/timesbd.ttf'
INK='#182b39'

def f(s=40,b=False): return ImageFont.truetype(BOLD if b else FONT,s)
def rect(d,xy,value,diagonal=False):
    d.rounded_rectangle(xy,14,fill='#dce8ee' if diagonal else '#f3f3f3',outline='#597686',width=3)
    ff=f(62,True); text=str(value)
    b=d.textbbox((0,0),text,font=ff)
    d.text(((xy[0]+xy[2]-d.textlength(text,font=ff))/2,(xy[1]+xy[3]-(b[3]-b[1]))/2-b[1]),text,font=ff,fill=INK)

matrix=Image.new('RGB',(1800,1000),'white'); d=ImageDraw.Draw(matrix)
d.text((35,10),'MA TRẬN ĐÁNH GIÁ',font=f(54,True),fill=INK)
d.text((35,100),'A  Phát hiện khóc: 67 mẫu',font=f(43,True),fill=INK)
d.text((950,100),'B  Bốn nhóm: 125 mẫu',font=f(43,True),fill=INK)
d.text((280,180),'Cột: nhãn dự đoán',font=f(38),fill=INK)
d.text((1100,180),'Cột: nhãn dự đoán',font=f(38),fill=INK)
for label,x in [('Không khóc',290),('Khóc',610)]: d.text((x,250),label,font=f(38),fill=INK)
for r,row in enumerate(det['confusion_matrix']):
    d.text((15,405+r*240),['Không khóc','Khóc'][r],font=f(36),fill=INK)
    for c,v in enumerate(row): rect(d,(280+c*260,310+r*240,540+c*260,550+r*240),v,r==c)
for c,label in enumerate('ABCD'): d.text((1140+c*160,250),label,font=f(40,True),fill=INK)
for r,row in enumerate(emo['confusion_matrix']):
    d.text((1000,342+r*120),'ABCD'[r],font=f(40,True),fill=INK)
    for c,v in enumerate(row): rect(d,(1080+c*160,310+r*120,1240+c*160,430+r*120),v,r==c)
d.text((35,830),'Hàng: nhãn thực; cột: nhãn dự đoán.',font=f(39),fill=INK)
d.text((35,890),'A: đau bụng   B: đói   C: cô đơn/sợ hãi   D: mệt/khó chịu',font=f(40),fill=INK)
d.text((35,950),'Nguồn: hồ sơ đánh giá INT8 lưu ngày 29–30/10/2026.',font=f(40),fill=INK)
matrix_path=WORK/'figures/confusion_verified.png'; matrix.save(matrix_path)

chart=Image.new('RGB',(1800,760),'white'); d=ImageDraw.Draw(chart)
d.text((30,15),'KẾT QUẢ ĐÁNH GIÁ VÀ MỤC TIÊU THIẾT KẾ',font=f(51,True),fill=INK)
d.rectangle((40,100,85,138),fill='#436f86'); d.text((105,95),'Đã đo trên máy tính',font=f(40),fill=INK)
d.rectangle((820,100,865,138),fill='#f2ead7',outline='#997a36',width=3)
d.text((885,95),'Mục tiêu thiết kế',font=f(40),fill=INK)
vals=[('Recall phát hiện',det['recall']*100,95),('Precision phát hiện',det['precision']*100,90),
      ('Accuracy bốn nhóm',emo['accuracy']*100,85),('Macro-F1 bốn nhóm × 100',emo['macro_f1']*100,75)]
for i,(label,actual,target) in enumerate(vals):
    y=205+i*125; x0=650; span=980
    d.text((25,y+20),label,font=f(41),fill=INK)
    d.rectangle((x0,y,x0+span*actual/100,y+34),fill='#436f86')
    d.rectangle((x0,y+42,x0+span*target/100,y+76),fill='#f2ead7',outline='#997a36',width=2)
    d.text((x0+span*actual/100+10,y-7),f'{actual:.2f}'.replace('.',','),font=f(35),fill=INK)
    d.text((x0+span*target/100+10,y+35),str(target),font=f(35),fill=INK)
for tick in [0,50,100]: d.text((640+980*tick/100,710),str(tick),font=f(38),fill=INK)
d.text((1690,710),'%',font=f(38),fill=INK)
chart_path=WORK/'figures/performance_verified.png'; chart.save(chart_path)

def find(prefix):
    return next(p for p in doc.paragraphs if p.text.startswith(prefix))

def paragraph(text,caption=False):
    p=doc.add_paragraph(text,'Caption' if caption else 'Normal')
    p.paragraph_format.first_line_indent=Cm(0 if caption else .75)
    if caption: p.alignment=WD_ALIGN_PARAGRAPH.CENTER
    return p._p

def pic(path):
    p=doc.add_paragraph(); p.alignment=WD_ALIGN_PARAGRAPH.CENTER
    p.paragraph_format.keep_with_next=True
    p.add_run().add_picture(str(path),width=Cm(16))
    return p._p

def new_table(headers,rows,widths):
    t=doc.add_table(rows=1,cols=3); t.autofit=False
    for c,txt in zip(t.rows[0].cells,headers): c.text=txt
    for row in rows:
        for c,txt in zip(t.add_row().cells,row): c.text=txt
    for ri,row in enumerate(t.rows):
        cant=OxmlElement('w:cantSplit'); row._tr.get_or_add_trPr().append(cant)
        for j,c in enumerate(row.cells):
            c.width=Cm(widths[j]); pr=c._tc.get_or_add_tcPr()
            if ri==0:
                sh=OxmlElement('w:shd'); sh.set(qn('w:fill'),'E9EEF2'); pr.append(sh)
            borders=OxmlElement('w:tcBorders')
            for edge in ['top','left','bottom','right']:
                b=OxmlElement('w:'+edge); b.set(qn('w:val'),'single'); b.set(qn('w:sz'),'4'); b.set(qn('w:color'),'A0ACB3'); borders.append(b)
            pr.append(borders)
            for p in c.paragraphs:
                p.alignment=WD_ALIGN_PARAGRAPH.LEFT; p.paragraph_format.space_after=Pt(3)
                for r in p.runs: r.font.name='Times New Roman'; r.font.size=Pt(13); r.bold=ri==0
    return t._tbl

def replace_between(start,end,content):
    a=find(start)._p; b=find(end)._p
    nodes=[]; cur=a.getnext()
    while cur is not b:
        nodes.append(cur); cur=cur.getnext()
    had_page_break=any(n.xpath('.//w:br[@w:type="page"]') for n in nodes)
    for n in nodes: n.getparent().remove(n)
    anchor=a
    for kind,value in content:
        if kind=='text': el=paragraph(value)
        elif kind=='caption': el=paragraph(value,True)
        elif kind=='image': el=pic(value)
        elif kind=='table': el=new_table(*value)
        anchor.addnext(el); anchor=el
    if had_page_break:
        p=doc.add_paragraph(); p.add_run().add_break(WD_BREAK.PAGE); anchor.addnext(p._p)

find('3.5.').text='3.5. Kết quả đánh giá AI trên tập kiểm tra'
replace_between('3.5.','3.6.',[
('text','Kết quả dưới đây lấy từ tệp đánh giá INT8 đã lưu của hai lần chạy: detector ngày 30/10/2026 và phân loại bốn nhóm ngày 29/10/2026. Tầng phát hiện được kiểm tra trên 67 mẫu, tầng phân loại trên 125 mẫu. Đây là kết quả trên máy tính; chất lượng của phiên bản tích hợp cần được kiểm tra riêng trên thiết bị.'),
('image',matrix_path),
('caption','Hình 6. Ma trận đánh giá phát hiện và phân loại. Nguồn: metrics.json của detector 20261030T051258_000545Z và student 20261029T173658_011411Z.'),
('text','Tầng phát hiện nhận đúng 31/38 mẫu không khóc và 22/29 mẫu khóc, có 7 báo nhầm và 7 bỏ sót. Precision, recall và F1 lớp khóc đều 75,86%; accuracy 79,10%. Tỷ lệ dương tính giả là 7/38 = 18,42%. Chỉ số theo từng mẫu này không tương đương số báo nhầm mỗi giờ trên luồng âm thanh liên tục.'),
('text','Tầng bốn nhóm nhận đúng 80/125 mẫu, đạt accuracy 64,00%; macro-F1 0,5071 và balanced accuracy 0,4940. F1 của các nhóm đau bụng, đói, cô đơn/sợ hãi, mệt/khó chịu lần lượt là 0,8333; 0,7342; 0,2000; 0,2609. Dự đoán lớp phổ biến nhất có macro-F1 0,1936 trên cùng bộ kiểm tra.'),
('text','Mẫu giữa các lớp chưa cân bằng: số mẫu kiểm tra tương ứng là 19, 79, 6 và 21. Nhóm cô đơn/sợ hãi ít mẫu nên kết quả dễ biến động. Tập kiểm tra detector chưa phủ đủ im lặng và tiếng cười; nhóm nguồn suy từ tên tệp chưa chứng minh độc lập theo trẻ. Các giới hạn này cần được xem xét khi diễn giải kết quả.')])

find('3.6.').text='3.6. Kế hoạch kiểm thử đầu cuối và trạng thái minh chứng'
rows=[
('Khoảng cách 0,5/1/2 m và nhiễu sinh hoạt.','Sự kiện được phát hiện; độ trễ trung vị và P95.','Chưa có biên bản thử trên thiết bị tích hợp.'),
('Nền không khóc trong ít nhất 2 giờ.','Số cảnh báo nhầm; thời lượng; số báo nhầm/giờ.','Chưa có bản ghi liên tục và thống kê sự kiện.'),
('Thiết bị chạy liên tục ít nhất 8 giờ.','Reset, mất mẫu, RAM nhỏ nhất; thời gian suy luận.','Có hồ sơ biên dịch; chưa có log chạy liên tục trên bo.'),
('SHT31 tại ba mức môi trường.','MAE nhiệt độ/độ ẩm và sai số lớn nhất so với chuẩn.','Chưa có số đo đối chiếu và dụng cụ tham chiếu được xác nhận.'),
('Ngắt mạng và phục hồi 10 lần.','Sự kiện thiếu/trùng và thời gian đồng bộ sau phục hồi.','Chưa có kết quả kiểm thử kết nối đầu cuối.'),
('Nhật ký, nhắc lịch và quyền chia sẻ.','Đúng hồ sơ, đúng giờ, đúng quyền và xác nhận.','Ứng dụng có adapter thử nghiệm; chưa có biên bản kết nối thiết bị thật.')]
replace_between('3.6.','4. KẾT QUẢ',[
('text','Nhóm phân biệt kết quả đánh giá AI trên máy tính với khả năng vận hành đầu cuối. Hồ sơ đã lưu xác nhận firmware biên dịch thành công; việc chạy trên mạch, cảm biến môi trường, đồng bộ và ứng dụng cần có phép kiểm tra riêng. Bảng 6 ghi trạng thái theo minh chứng hiện có, không gán số đo khi chưa có dữ liệu.'),
('caption','Bảng 6. Các phép kiểm tra đầu cuối và trạng thái minh chứng'),
('table',(['Phép kiểm tra','Chỉ số cần ghi','Trạng thái kết quả'],rows,[5.1,5.2,5.7])),
('text','Nguồn: build_validation.json, RECALL_INTEGRATION.md và mô tả adapter thiết bị trong ứng dụng. Kết quả biên dịch không xác nhận hiệu năng trên bo.'),
('text','Khi thực hiện, mỗi phép thử ghi thời gian, phiên bản, nguồn âm, vị trí, độ ồn và đơn vị đo. Nhật ký sự kiện phải cho phép đối chiếu thời điểm khóc, phát cảnh báo và nhận trên ứng dụng. Số đo nhiệt độ/độ ẩm phải kèm thiết bị tham chiếu; kết quả không được suy từ thông số danh định của chip.')])

replace_between('4.1.','4.2.',[
('text','Kết quả hiện có cho phép đánh giá hai mô hình trên các bộ kiểm tra đã lưu. Hình 7 đối chiếu số đo trên máy tính với mục tiêu thiết kế; các cột mục tiêu không đại diện cho kết quả đã đạt. Cảnh báo, cảm biến và đồng bộ đầu cuối được xem xét riêng theo trạng thái ở Bảng 6.'),
('image',chart_path),
('caption','Hình 7. Kết quả đánh giá trên máy tính và mục tiêu thiết kế. Nguồn: metrics.json của hai lần chạy ngày 29–30/10/2026; mục tiêu do nhóm đề xuất.'),
('text','Precision và recall tầng phát hiện hiện là 75,86%, chưa đạt mục tiêu 90% và 95%. Tầng bốn nhóm có accuracy 64,00% và macro-F1 0,5071, chưa đạt mục tiêu 85% và 0,75. Ưu tiên tiếp theo là cải thiện dữ liệu, kiểm tra nguồn độc lập và xác nhận hiệu năng trên bo, trước khi kết luận phiên bản tích hợp đạt yêu cầu.')])
replace_between('4.3.','4.4.',[
('text','CrySense đã có mô hình gọn, dữ liệu đánh giá trên máy tính và hồ sơ firmware biên dịch thành công. Những kết quả này là cơ sở phát triển nguyên mẫu. Chưa có đủ minh chứng để kết luận phiên bản hai tầng với SHT31 và ứng dụng đã vận hành tin cậy trong điều kiện thực tế. Các chức năng chưa kiểm chứng được giữ ở mức thiết kế và hướng hoàn thiện.')])

# Remove the bibliography section and its preceding page break; retain one
# page break before the appendix. Keep local provenance in figure/table captions.
a=find('TÀI LIỆU THAM KHẢO')._p
appendix_headings=[p for p in doc.paragraphs if p.text.startswith('PHỤ LỤC MINH CHỨNG')]
b=appendix_headings[0]._p if appendix_headings else doc._element.body.sectPr
start=a.getprevious()
if start is None or not start.xpath('.//w:br[@w:type="page"]'): start=a
cur=start
while cur is not b:
    nxt=cur.getnext(); cur.getparent().remove(cur); cur=nxt
if appendix_headings:
    p=doc.add_paragraph(); p.add_run().add_break(WD_BREAK.PAGE); b.addprevious(p._p)

for p in doc.paragraphs:
    text=p.text
    if text.startswith('Tổng quan của Wolke'):
        p.text='Từ nhu cầu trên, nhóm tập trung vào phát hiện sự kiện, tổ chức lịch sử và hỗ trợ người chăm sóc kiểm tra thông tin. Hiệu quả sử dụng cần đánh giá bằng số đo kỹ thuật và phản hồi thực tế, không suy ra từ số chức năng được thiết kế.'
    elif text.startswith('Các ma trận lớn và Bảng 6'):
        p.text='Dữ liệu hiện có còn ít và mất cân bằng; chưa xác nhận độc lập theo trẻ ở mọi nguồn. Nhãn phụ thuộc cách gán và hoàn cảnh thu, nên kết quả không xác lập nguyên nhân khóc. Bộ kiểm tra tiếp theo cần phủ đầy đủ tiếng cười, im lặng và nhiễu sinh hoạt.'
    elif text.startswith('Nguồn: Bốn dòng đầu theo giá tham khảo'):
        p.text='Nguồn: giá tham khảo ngày 06/11/2026 từ Thegioiic, Hshop, Điện Tử Tuyết Nga, Điện Tử Tương Lai và Nshop; các khoản phân bổ do nhóm lập. Ngân sách chưa phải chi thực tế.'
    elif text.startswith('Nguồn: Hiện có theo'):
        p.text='Nguồn: data_summary.json và bản chia tập đã lưu của hai tác vụ; mục tiêu mở rộng do nhóm đề xuất. Thứ tự chia tập: huấn luyện / xác thực / kiểm tra.'
    elif text.startswith('Các bước gồm kiểm tra thu âm và nguồn'):
        p.text='Quy trình hoàn thiện gồm kiểm tra thu âm và nguồn, tích hợp hai tầng, lắp SHT31, hoàn thiện kết nối và thử đầu cuối. Mỗi vòng lưu vấn đề, thay đổi, phiên bản và kết luận. Khi đổi cấu hình, nhóm chạy lại phép đo liên quan. Nhật ký, ảnh nguyên mẫu và đóng góp thành viên được ghi nhận trong quá trình thực hiện; các hồ sơ này cần được đối chiếu trước nghiệm thu.'
    elif text.startswith('B. Ví dụ mô tả một phép kiểm tra'):
        p.text='B. Nội dung biên bản kiểm tra'
    elif text.startswith('Mã MH-04;'):
        p.text='Biên bản ghi mã phép thử, ngày giờ, người thực hiện bằng mã thành viên, cấu hình phần cứng, phiên bản phần mềm, điều kiện, đầu vào và số đo có đơn vị. Mọi kết luận được gắn với log, ảnh hoặc bản ghi gốc. Các phép thử chưa thực hiện không được ghi là đã hoàn thành.'
    elif text.startswith('Trước khi nộp, đối chiếu lĩnh vực'):
        p.text='Trước khi nộp, đối chiếu lĩnh vực đăng ký; kiểm tra nguồn dữ liệu, chi phí thực tế, phiên bản và đóng góp. Bổ sung minh chứng cho các mục chưa kiểm chứng ở Bảng 6. Sau khi cập nhật số liệu và hình ảnh, kiểm tra lại giới hạn 15 trang kể cả bìa và phụ lục.'
    if re.search(r'\[\d+\]',p.text):
        p.text=re.sub(r'\s*\[\d+\](?:\s*(?:[,;]|[–-])\s*\[\d+\])*', '',p.text)
    # Do not accidentally preserve a statement that described removed content.
    if any(t in p.text for t in ['giả định','minh họa','MH-AI','MH-01','MH-04','MH-06']):
        p.text='Các nội dung chưa có kết quả kiểm chứng được ghi theo trạng thái thực hiện và bổ sung khi có minh chứng gốc.'

statuses=[
('Đặc tả đã có; phiên bản tích hợp mới chưa nghiệm thu.'),
('Bản chia tập hiện có đã lưu; quyền sử dụng các nguồn mới cần xác nhận.'),
('Hình 6 lấy từ kết quả đánh giá INT8 lưu ngày 29–30/10/2026.'),
('Firmware biên dịch thành công; chưa có log chạy đầu cuối trên bo.'),
('Có ứng dụng và adapter thử nghiệm; chưa có biên bản kết nối thật.'),
('Ngân sách 1.500.000 đồng; chi thực tế và đóng góp chưa xác nhận.')]
if appendix_headings:
    appendix=doc.tables[-1]
    for row,status in zip(appendix.rows[1:],statuses): row.cells[2].text=status

for table in doc.tables:
    for row in table.rows:
        for cell in row.cells:
            for p in cell.paragraphs:
                if re.search(r'\[\d+\]',p.text): p.text=re.sub(r'\s*\[\d+\]','',p.text)
                for run in p.runs: run.font.name='Times New Roman'; run.font.size=Pt(13)

for prefix in ['1.3.','2.4. Ứng dụng']:
    find(prefix).paragraph_format.page_break_before=True

all_text='\n'.join(p.text for p in doc.paragraphs)+'\n'+'\n'.join(c.text for t in doc.tables for r in t.rows for c in r.cells)
assert all(t not in all_text for t in ['giả định','minh họa','MH-AI','MH-01','TÀI LIỆU THAM KHẢO'])
assert len(doc.inline_shapes)==7
assert sum(map(sum,det['confusion_matrix']))==67
assert sum(map(sum,emo['confusion_matrix']))==125
doc.core_properties.author=''; doc.core_properties.last_modified_by=''
doc.save(OUT)
(WORK/'verified_manifest.json').write_text(json.dumps({'output':str(OUT),'matrix_samples':[67,125],
    'detector':det['confusion_matrix'],'four_class':emo['confusion_matrix'],
    'bibliography_removed':True,'figure_count':len(doc.inline_shapes),'table_count':len(doc.tables)},ensure_ascii=False,indent=2),encoding='utf-8')
print(str(OUT))
