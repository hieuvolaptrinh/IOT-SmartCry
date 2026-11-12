from pathlib import Path
import json, math, re, hashlib
from PIL import Image, ImageDraw, ImageFont
from docx import Document
from docx.shared import Cm, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT
from docx.opc.constants import RELATIONSHIP_TYPE as RT

ROOT = Path(__file__).resolve().parents[2]
WORK = Path(__file__).resolve().parent
FIG = WORK / 'figures'
FIG.mkdir(exist_ok=True)
OUT = ROOT / 'output' / 'CrySense_Bao_cao_Phu_luc_3_1tr5.docx'
DET = ROOT / 'baby-cry-dection/output_v4_transfer/20261030T051258_000545Z'
EMO = ROOT / 'baby-emotion/output_v3_4class/20261029T173658_011411Z'
dm = json.loads((DET/'metrics.json').read_text(encoding='utf-8'))
em = json.loads((EMO/'metrics.json').read_text(encoding='utf-8'))

# These counts are an explicitly hypothetical reporting example, not new tests.
EXAMPLE_DETECTOR = [[420, 30], [15, 285]]
EXAMPLE_CLASSES = [[130,8,5,7],[6,129,7,8],[5,9,127,9],[6,5,9,130]]
def matrix_metrics(matrix):
    n=sum(map(sum,matrix)); k=len(matrix)
    recalls=[]; precisions=[]; f1s=[]
    for i in range(k):
        tp=matrix[i][i]; support=sum(matrix[i]); predicted=sum(row[i] for row in matrix)
        recall=tp/support; precision=tp/predicted
        recalls.append(recall); precisions.append(precision)
        f1s.append(2*precision*recall/(precision+recall))
    return {'n':n,'accuracy':sum(matrix[i][i] for i in range(k))/n,
            'precision':precisions,'recall':recalls,'f1':f1s,
            'macro_f1':sum(f1s)/k,'balanced_accuracy':sum(recalls)/k}
EXD=matrix_metrics(EXAMPLE_DETECTOR)
EXC=matrix_metrics(EXAMPLE_CLASSES)
def vn(num,places=2): return f'{num:.{places}f}'.replace('.',',')

# Self-drawn diagrams. No logos, people, photographs or external visual assets.
FONT = 'C:/Windows/Fonts/times.ttf'
BOLD = 'C:/Windows/Fonts/timesbd.ttf'
INK = '#182b39'
BLUE = '#eaf0f4'
EDGE = '#567080'

def font(size=44, bold=False):
    return ImageFont.truetype(BOLD if bold else FONT, size)

def canvas(h):
    im = Image.new('RGB', (1800, h), 'white')
    return im, ImageDraw.Draw(im)

def wrap(draw, text, width, f):
    lines=[]
    for part in text.split('\n'):
        line=''
        for word in part.split():
            trial=(line+' '+word).strip()
            if draw.textlength(trial, font=f)>width and line:
                lines.append(line); line=word
            else: line=trial
        lines.append(line)
    return lines

def box(d, xy, text, size=46, fill=BLUE, bold=False):
    x1,y1,x2,y2=xy
    d.rounded_rectangle(xy, radius=15, fill=fill, outline=EDGE, width=3)
    f=font(size,bold)
    lines=wrap(d,text,x2-x1-28,f)
    while len(lines)*(size+10)>y2-y1-24:
        size-=1; f=font(size,bold); lines=wrap(d,text,x2-x1-28,f)
    lineh=size+10
    yy=(y1+y2-len(lines)*lineh)/2
    for line in lines:
        d.text(((x1+x2-d.textlength(line,font=f))/2, yy), line, font=f, fill=INK)
        yy+=lineh

def arrow(d, start, end, color=EDGE, width=5):
    d.line([start,end],fill=color,width=width)
    angle=math.atan2(end[1]-start[1],end[0]-start[0])
    pts=[end,(end[0]-19*math.cos(angle-.5),end[1]-19*math.sin(angle-.5)),
         (end[0]-19*math.cos(angle+.5),end[1]-19*math.sin(angle+.5))]
    d.polygon(pts,fill=color)

def draw_figures():
    im,d=canvas(690)
    box(d,(20,50,400,230),'Âm thanh\nNhiệt độ và độ ẩm')
    box(d,(540,50,1190,230),'Thiết bị ESP32-S3\nAI hai tầng và tạo sự kiện',bold=True)
    box(d,(1340,50,1780,230),'Cảnh báo tại chỗ\nHoạt động khi mất mạng')
    arrow(d,(400,140),(540,140)); arrow(d,(1190,140),(1340,140))
    box(d,(540,420,1190,620),'Dịch vụ đồng bộ\nNhận sự kiện và phân phối cảnh báo')
    box(d,(1340,420,1780,620),'Ứng dụng\nNhật ký và người chăm sóc')
    arrow(d,(865,230),(865,420)); arrow(d,(1190,520),(1340,520))
    d.text((900,295),'Wi-Fi',font=font(43),fill=INK)
    box(d,(20,420,400,620),'BLE\nGhép nối và cấu hình')
    arrow(d,(210,420),(540,210)); arrow(d,(1340,580),(1190,580))
    im.save(FIG/'architecture.png')

    im,d=canvas(600)
    box(d,(20,40,430,200),'Micro INMP441\nÂm thanh số I2S')
    box(d,(20,360,430,540),'SHT31 qua I2C\nNhiệt độ và độ ẩm')
    box(d,(650,170,1150,390),'ESP32-S3 N16R8\nAI và xử lý ngữ cảnh',bold=True)
    box(d,(1360,40,1780,200),'Khối cảnh báo\nÂm thanh hoặc đèn')
    box(d,(1360,360,1780,540),'Khối nguồn\nCấp nguồn và bảo vệ')
    arrow(d,(430,120),(650,230)); arrow(d,(430,450),(650,330))
    arrow(d,(1150,230),(1360,120)); arrow(d,(1360,450),(1150,330))
    im.save(FIG/'hardware.png')

    im,d=canvas(790)
    box(d,(20,25,460,185),'Âm thanh mono 16 kHz\nKiểm tra tính liên tục')
    box(d,(660,25,1120,185),'Tầng 1\nKhóc hoặc không khóc',bold=True)
    box(d,(1320,25,1780,185),'Xác nhận sự kiện\n2 trong 3 cửa sổ')
    arrow(d,(460,105),(660,105)); arrow(d,(1120,105),(1320,105))
    box(d,(1320,330,1780,500),'Cảnh báo phát hiện khóc\nKhông chờ phân loại')
    arrow(d,(1550,185),(1550,330))
    box(d,(660,330,1120,500),'Tầng 2\nPhân loại bốn nhóm nhãn',bold=True)
    arrow(d,(1320,390),(1120,390))
    box(d,(20,330,460,500),'Chưa đủ tin cậy\nKhông ép chọn nguyên nhân')
    arrow(d,(660,415),(460,415))
    box(d,(660,620,1780,770),'Kết hợp ngữ cảnh và nhật ký → Gợi ý kiểm tra → Người chăm sóc xác nhận')
    arrow(d,(890,500),(890,620))
    im.save(FIG/'ai_flow.png')

    im,d=canvas(640)
    boxes=[((20,40,520,220),'1  Nhận sự kiện\nNhãn và môi trường phòng'),
           ((650,40,1150,220),'2  Tham chiếu nhật ký\nBú, ngủ và chăm sóc'),
           ((1280,40,1780,220),'3  Gợi ý kiểm tra\nKèm mức tin cậy'),
           ((1280,390,1780,590),'4  Người chăm sóc\nXác nhận và phản hồi'),
           ((650,390,1150,590),'5  Ghi nhật ký\nĐồng bộ và chống trùng'),
           ((20,390,520,590),'6  Cập nhật thói quen\nLịch nhắc có thể chỉnh')]
    for xy,t in boxes: box(d,xy,t)
    arrow(d,(520,130),(650,130)); arrow(d,(1150,130),(1280,130))
    arrow(d,(1530,220),(1530,390)); arrow(d,(1280,490),(1150,490))
    arrow(d,(650,490),(520,490)); arrow(d,(270,390),(270,220))
    im.save(FIG/'care_flow.png')

    im,d=canvas(1000)
    d.text((35,10),'MA TRẬN GIẢ ĐỊNH MINH HỌA — CHƯA ĐO THỰC TẾ',font=font(49,True),fill=INK)
    d.text((35,100),'A  Phát hiện khóc: 750 mẫu giả định',font=font(41,True),fill=INK)
    d.text((950,100),'B  Bốn nhóm: 600 mẫu giả định',font=font(41,True),fill=INK)
    d.text((270,180),'Cột: nhãn dự đoán',font=font(38),fill=INK)
    d.text((1110,180),'Cột: nhãn dự đoán',font=font(38),fill=INK)
    x0,y0,w,h=280,310,260,240
    for label,x in [('Không khóc',290),('Khóc',610)]: d.text((x,250),label,font=font(38),fill=INK)
    for r,(label,row) in enumerate(zip(['Không khóc','Khóc'],EXAMPLE_DETECTOR)):
        d.text((15,y0+r*h+95),label,font=font(36),fill=INK)
        for c,v in enumerate(row):
            box(d,(x0+c*w,y0+r*h,x0+(c+1)*w,y0+(r+1)*h),str(v),size=82,
                fill='#f4ecd8' if r==c else '#f4f4f4',bold=True)
    x0,y0,w,h=1080,310,160,120
    for c,label in enumerate('ABCD'): d.text((x0+c*w+60,250),label,font=font(40,True),fill=INK)
    for r,row in enumerate(EXAMPLE_CLASSES):
        d.text((1000,y0+r*h+32),'ABCD'[r],font=font(40,True),fill=INK)
        for c,v in enumerate(row):
            box(d,(x0+c*w,y0+r*h,x0+(c+1)*w,y0+(r+1)*h),str(v),size=55,
                fill='#f4ecd8' if r==c else '#f4f4f4',bold=True)
    d.text((35,830),'Hàng: nhãn thực theo kịch bản; cột: nhãn dự đoán giả định.',font=font(39),fill=INK)
    d.text((35,890),'A: đau bụng   B: đói   C: cô đơn/sợ hãi   D: mệt/khó chịu',font=font(40),fill=INK)
    d.text((35,950),'Nguồn: kịch bản MH-AI; không trích từ metrics.json.',font=font(41,True),fill=INK)
    im.save(FIG/'confusion.png')

    # Measurement and design targets use separate colors and explicit labels.
    im,d=canvas(760)
    d.text((30,15),'KỊCH BẢN GIẢ ĐỊNH VÀ MỤC TIÊU THIẾT KẾ',font=font(51,True),fill=INK)
    d.rectangle((40,100,85,138),fill='#436f86')
    d.text((105,95),'Giả định minh họa, chưa đo',font=font(40),fill=INK)
    d.rectangle((820,100,865,138),fill='#f2ead7',outline='#997a36',width=3)
    d.text((885,95),'Mục tiêu chưa đo',font=font(40),fill=INK)
    metrics=[('Recall phát hiện',EXD['recall'][1]*100,95),
             ('Precision phát hiện',EXD['precision'][1]*100,90),
             ('Accuracy bốn nhóm',EXC['accuracy']*100,85),
             ('Macro-F1 bốn nhóm × 100',EXC['macro_f1']*100,75)]
    x0,span=650,980
    for i,(name,actual,target) in enumerate(metrics):
        y=205+i*125
        d.text((25,y+20),name,font=font(41),fill=INK)
        d.rectangle((x0,y,x0+span*actual/100,y+34),fill='#436f86')
        d.rectangle((x0,y+42,x0+span*target/100,y+76),fill='#f2ead7',outline='#997a36',width=2)
        d.text((x0+span*actual/100+10,y-7),f'{actual:.2f}'.replace('.',','),font=font(35),fill=INK)
        d.text((x0+span*target/100+10,y+35),str(target),font=font(35),fill=INK)
    for tick in [0,50,100]:
        tx=x0+span*tick/100
        d.text((tx-10,710),str(tick),font=font(38),fill=INK)
    d.text((1690,710),'%',font=font(38),fill=INK)
    im.save(FIG/'performance_targets.png')

    im,d=canvas(680)
    d.text((35,10),'QUY MÔ DỮ LIỆU HIỆN CÓ VÀ KẾ HOẠCH MỞ RỘNG',font=font(49,True),fill=INK)
    d.text((35,90),'Đơn vị: bản ghi nguồn; không tính bản tăng cường hoặc đoạn cắt trùng.',font=font(40),fill=INK)
    x0,span=600,1000
    for i,(name,current,goal) in enumerate([('Phát hiện khóc',432,5000),('Phân loại bốn nhóm',619,4000)]):
        y=220+i*180
        d.text((35,y+35),name,font=font(45),fill=INK)
        d.rectangle((x0,y,x0+span*current/5000,y+42),fill='#436f86')
        d.text((x0+span*current/5000+18,y-3),f'{current} hiện có',font=font(39),fill=INK)
        d.rectangle((x0,y+65,x0+span*goal/5000,y+107),fill='#f2ead7',outline='#997a36',width=3)
        d.text((x0+span*goal/5000+15,y+63),f'{goal:,}'.replace(',','.'),font=font(39),fill=INK)
    d.text((45,610),'Màu vàng là chỉ tiêu thu thập mới; chưa phải dữ liệu hoặc kết quả đã đạt.',font=font(42,True),fill=INK)
    im.save(FIG/'data_expansion.png')

doc=Document()
sec=doc.sections[0]
sec.page_width=Cm(21); sec.page_height=Cm(29.7)
sec.top_margin=Cm(2); sec.bottom_margin=Cm(2)
sec.left_margin=Cm(3); sec.right_margin=Cm(2)
sec.header_distance=Cm(.8); sec.footer_distance=Cm(.8)
sec.different_first_page_header_footer=True

for name in ['Normal','Title','Subtitle','Heading 1','Heading 2','Heading 3','Caption']:
    s=doc.styles[name]
    s.font.name='Times New Roman'; s.font.size=Pt(13); s.font.color.rgb=RGBColor(0,0,0)
    s.element.get_or_add_rPr().get_or_add_rFonts().set(qn('w:eastAsia'),'Times New Roman')
    pf=s.paragraph_format
    pf.line_spacing=1; pf.space_before=Pt(0); pf.space_after=Pt(3)
    if name.startswith('Heading'):
        pf.space_before=Pt(7); pf.space_after=Pt(4); pf.keep_with_next=True
        s.font.bold=True
    if name=='Title':
        s.font.size=Pt(18); s.font.bold=True
    if name=='Caption':
        s.font.italic=True; s.font.bold=False
        pf.alignment=WD_ALIGN_PARAGRAPH.CENTER
doc.styles['Normal'].paragraph_format.alignment=WD_ALIGN_PARAGRAPH.JUSTIFY
doc.styles['Normal'].paragraph_format.widow_control=True

footer=sec.footer.paragraphs[0]
footer.alignment=WD_ALIGN_PARAGRAPH.CENTER
fld=OxmlElement('w:fldSimple'); fld.set(qn('w:instr'),'PAGE'); footer._p.append(fld)
doc.core_properties.title='CrySense Hệ thống AIoT hỗ trợ theo dõi và phân tích tiếng khóc của trẻ nhỏ'
doc.core_properties.subject='Báo cáo kết quả thực hiện dự án dự thi theo Phụ lục 3'
doc.core_properties.author=''; doc.core_properties.last_modified_by=''
doc.core_properties.keywords=''; doc.core_properties.comments=''

page_index=[]
def page(label):
    if page_index: doc.add_page_break()
    page_index.append(label)

def p(text='',bold=False,align=None):
    par=doc.add_paragraph()
    par.paragraph_format.first_line_indent=Cm(.75) if text and not bold else Cm(0)
    if align is not None: par.alignment=align
    # Distinguish exact fields requiring completion while leaving ordinary prose black.
    for part in re.split(r'(\[Cần bổ sung[^\]]*\])',text):
        run=par.add_run(part); run.bold=bold
        if part.startswith('[Cần bổ sung'):
            sh=OxmlElement('w:shd'); sh.set(qn('w:fill'),'FFF2CC'); run._r.get_or_add_rPr().append(sh)
    return par

def h(text,level=2): return doc.add_paragraph(text, f'Heading {level}')

def caption(text):
    return doc.add_paragraph(text,'Caption')

def link(par,label,url):
    rel=par.part.relate_to(url,RT.HYPERLINK,is_external=True)
    hl=OxmlElement('w:hyperlink'); hl.set(qn('r:id'),rel)
    run=OxmlElement('w:r'); pr=OxmlElement('w:rPr')
    fonts=OxmlElement('w:rFonts')
    for key in ['ascii','hAnsi','eastAsia','cs']: fonts.set(qn('w:'+key),'Times New Roman')
    pr.append(fonts)
    size=OxmlElement('w:sz'); size.set(qn('w:val'),'26'); pr.append(size)
    run.append(pr); txt=OxmlElement('w:t'); txt.text=label; run.append(txt)
    hl.append(run); par._p.append(hl)

def figure(name,text,width=16):
    par=doc.add_paragraph()
    par.alignment=WD_ALIGN_PARAGRAPH.CENTER
    par.paragraph_format.keep_with_next=True
    par.add_run().add_picture(str(FIG/name),width=Cm(width))
    caption(text)

def table(headers,rows,widths=None,number=None,title=None,source=None):
    if title:
        cap=caption(f'Bảng {number}. {title}')
        cap.paragraph_format.keep_with_next=True
    t=doc.add_table(rows=1, cols=len(headers))
    t.alignment=WD_TABLE_ALIGNMENT.CENTER
    t.autofit=False
    if widths is None: widths=[16/len(headers)]*len(headers)
    for col,w in zip(t.columns,widths): col.width=Cm(w)
    for c,txt in zip(t.rows[0].cells,headers):
        c.text=txt
        sh=OxmlElement('w:shd'); sh.set(qn('w:fill'),'E9EEF2'); c._tc.get_or_add_tcPr().append(sh)
    repeat=OxmlElement('w:tblHeader'); t.rows[0]._tr.get_or_add_trPr().append(repeat)
    for row in rows:
        cells=t.add_row().cells
        for c,txt in zip(cells,row): c.text=str(txt)
    for ri,row in enumerate(t.rows):
        cant=OxmlElement('w:cantSplit'); row._tr.get_or_add_trPr().append(cant)
        for j,c in enumerate(row.cells):
            c.width=Cm(widths[j]); c.vertical_alignment=WD_CELL_VERTICAL_ALIGNMENT.CENTER
            pr=c._tc.get_or_add_tcPr()
            mar=OxmlElement('w:tcMar')
            for edge in ['top','left','bottom','right']:
                el=OxmlElement('w:'+edge); el.set(qn('w:w'),'65'); el.set(qn('w:type'),'dxa'); mar.append(el)
            pr.append(mar)
            borders=OxmlElement('w:tcBorders')
            for edge in ['top','left','bottom','right']:
                el=OxmlElement('w:'+edge); el.set(qn('w:val'),'single'); el.set(qn('w:sz'),'4'); el.set(qn('w:color'),'A0ACB3'); borders.append(el)
            pr.append(borders)
            for par in c.paragraphs:
                par.alignment=WD_ALIGN_PARAGRAPH.LEFT
                par.paragraph_format.space_after=Pt(2)
                par.paragraph_format.line_spacing=1
                for run in par.runs:
                    run.font.name='Times New Roman'; run.font.size=Pt(13); run.bold=ri==0
                    if '[Cần bổ sung' in run.text:
                        sh=OxmlElement('w:shd'); sh.set(qn('w:fill'),'FFF2CC'); run._r.get_or_add_rPr().append(sh)
    if source:
        q=p('Nguồn: '+source); q.paragraph_format.first_line_indent=Cm(0); q.runs[0].italic=True
    return t

draw_figures()

# PAGE 1
page('Bìa')
p('BÁO CÁO KẾT QUẢ THỰC HIỆN DỰ ÁN DỰ THI',True,WD_ALIGN_PARAGRAPH.CENTER)
p('CUỘC THI NGHIÊN CỨU KHOA HỌC KỸ THUẬT',True,WD_ALIGN_PARAGRAPH.CENTER)
p('NĂM HỌC 2026–2027',False,WD_ALIGN_PARAGRAPH.CENTER)
for _ in range(4): p()
title=doc.add_paragraph('CRYSENSE', 'Title'); title.alignment=WD_ALIGN_PARAGRAPH.CENTER
title=doc.add_paragraph('HỆ THỐNG AIoT HỖ TRỢ THEO DÕI\nVÀ PHÂN TÍCH TIẾNG KHÓC CỦA TRẺ NHỎ','Title')
title.alignment=WD_ALIGN_PARAGRAPH.CENTER
title.paragraph_format.space_after=Pt(18)
p('Loại dự án: Dự án kỹ thuật',False,WD_ALIGN_PARAGRAPH.CENTER)
p('Lĩnh vực đề xuất: Hệ thống nhúng',False,WD_ALIGN_PARAGRAPH.CENTER)
for _ in range(5): p()
p('Báo cáo theo cấu trúc Phụ lục 3',False,WD_ALIGN_PARAGRAPH.CENTER)
p('Tháng 11 năm 2026',False,WD_ALIGN_PARAGRAPH.CENTER)

# PAGE 2
page('1 Vấn đề nghiên cứu')
h('1. VẤN ĐỀ NGHIÊN CỨU HOẶC CẦN GIẢI QUYẾT',1)
h('1.1. Nhu cầu thực tiễn')
p('CrySense được thiết kế để hỗ trợ người chăm sóc nhận biết sự kiện trẻ khóc, theo dõi diễn biến và kiểm tra nhu cầu của trẻ dựa trên âm thanh cùng nhật ký chăm sóc. Hệ thống gồm thiết bị xử lý tại biên, ứng dụng di động và dịch vụ đồng bộ. Giá trị cần kiểm chứng là khả năng cung cấp thông tin đúng lúc, có ngữ cảnh và có phản hồi của người chăm sóc.')
p('Trẻ nhỏ chưa diễn đạt nhu cầu bằng lời. Trong sinh hoạt, người chăm sóc thường phải kết hợp tiếng khóc với thời điểm bú, giấc ngủ, môi trường phòng và quan sát trực tiếp. Khi làm việc ở vị trí khác hoặc thay ca chăm sóc, thông tin này có thể bị phân tán giữa nhiều người và khó theo dõi liên tục.')
p('Tổng quan của Wolke và cộng sự tổng hợp 28 nghiên cứu nhật ký với 8.690 trẻ; thời gian quấy và khóc trung bình trong sáu tuần đầu khoảng 117–133 phút mỗi ngày [1]. Đây là dữ liệu nghiên cứu quốc tế, không phải khảo sát của nhóm tại Việt Nam. Kết quả cho thấy tiếng khóc là một phần thường gặp trong chăm sóc trẻ, nhưng không chứng minh một nguyên nhân cụ thể chỉ từ âm thanh.')
h('1.2. Các hướng giải quyết và khoảng trống')
table(['Hướng tiếp cận','Khả năng đáp ứng','Hạn chế cần xem xét'],[
('Theo dõi trực tiếp','Quan sát biểu hiện và hoàn cảnh của trẻ.','Phụ thuộc người có mặt; nhật ký khó thống nhất khi đổi người chăm sóc.'),
('Truyền âm hoặc camera','Cho phép nghe hoặc xem từ vị trí khác.','Người dùng vẫn phải theo dõi, diễn giải và ghi lại sự kiện.'),
('Nhận diện tiếng khóc','Tự động phát hiện sự kiện trong âm thanh.','Kết quả âm thanh đơn lẻ thiếu thông tin về bú, ngủ và điều kiện phòng.'),
('CrySense kết hợp ngữ cảnh','Gắn phát hiện khóc với môi trường, lịch sử và phản hồi.','Cần kiểm tra đồng thời chất lượng AI, độ trễ, kết nối và tính đúng của gợi ý.')
],[3.3,5.7,7],1,'So sánh các hướng giải quyết theo chức năng','Nhóm nghiên cứu phân tích theo chức năng; không phải kết quả thử nghiệm sản phẩm thương mại.')
p('Khoảng trống nhóm lựa chọn là một quy trình thống nhất từ phát hiện, cảnh báo đến kiểm tra và ghi nhận kết quả chăm sóc. Mỗi bước phải truy vết được để người dùng biết thông tin đến từ cảm biến, từ AI hay từ nội dung đã nhập.')

# PAGE 3
page('1 Mục tiêu và tiêu chí')
h('1.3. Mục tiêu và yêu cầu thiết kế')
p('Mục tiêu tổng quát là xây dựng hệ thống AIoT, kết hợp trí tuệ nhân tạo với thiết bị kết nối, để phát hiện tiếng khóc tại chỗ và cung cấp thông tin hỗ trợ chăm sóc trên ứng dụng. Nhóm tổ chức đánh giá theo các yêu cầu dưới đây. Các mốc số là mục tiêu thiết kế ban đầu, không phải kết quả đã đạt; chúng được chốt trước phép kiểm tra cuối cùng.')
table(['Yêu cầu','Mục tiêu thiết kế','Cách đánh giá'],[
('Phát hiện khóc','Recall ≥ 95%; precision ≥ 90% trên tập kiểm tra độc lập.','Nêu cỡ mẫu, TP, FP, FN và ma trận nhầm lẫn.'),
('Phân loại bốn nhóm','Accuracy ≥ 85%; macro-F1 ≥ 0,75; có trạng thái chưa tin cậy.','So với lớp phổ biến nhất; báo cáo đủ chất lượng từng lớp.'),
('Nén mô hình','Giảm dung lượng; macro-F1 hoặc F1 giảm không quá 0,03.','So sánh float32 và INT8 với cùng dữ liệu, cùng quy tắc.'),
('Cảnh báo đầu cuối','Trung vị độ trễ tại chỗ ≤ 5 giây; báo nhầm ≤ 1 lần/giờ.','Đo theo sự kiện trên âm thanh liên tục; công bố P95.'),
('Ổn định và đồng bộ','Chạy thử 8 giờ; không mất sự kiện trong giới hạn hàng đợi đã công bố.','Lưu log; ngắt mạng, khởi động lại và kiểm tra chống trùng.'),
('Ứng dụng và chia sẻ','Mọi ca kiểm tra chức năng đã định nghĩa đều đạt.','Kiểm tra nhật ký, nhắc lịch, phân quyền và xác nhận cảnh báo.')
],[3.3,6,6.7],2,'Mục tiêu thiết kế và phương pháp kiểm chứng','Nhóm nghiên cứu đề xuất cho phiên bản tích hợp; cần đánh giá lại bằng số đo.')
h('1.4. Đối tượng sử dụng và phạm vi')
p('Người dùng dự kiến là cha mẹ và người chăm sóc được cấp quyền. Thiết bị được xem xét trong môi trường phòng ở, tại vị trí đặt và mức âm đã mô tả trong biên bản thử. Nhiệt độ và độ ẩm là thông số không khí quanh cảm biến, không phải nhiệt độ cơ thể hoặc tình trạng sinh lý của trẻ.')
p('Đầu ra AI là nhãn tham khảo từ dữ liệu, không xác định chắc chắn nguyên nhân tiếng khóc. Sản phẩm không thay thế quan sát trực tiếp, không đo hô hấp hoặc giấc ngủ sinh lý và không tự động đưa ra chẩn đoán hay quyết định điều trị.')
h('1.5. Đóng góp kỹ thuật dự kiến')
p('Đóng góp tập trung ở việc phối hợp AI hai tầng với xác nhận sự kiện, duy trì cảnh báo tại chỗ khi mất mạng, và khép kín thông tin bằng phản hồi của người chăm sóc. Mức độ hữu ích của sự phối hợp này phải được đối chiếu với cấu hình chỉ dùng âm thanh và các phép kiểm tra chức năng, thay vì suy ra từ số lượng tính năng.')

# PAGE 4
page('2 Kiến trúc tổng thể')
h('2. THIẾT KẾ VÀ PHƯƠNG PHÁP NGHIÊN CỨU',1)
h('2.1. Lựa chọn giải pháp và kiến trúc tổng thể')
p('Nhóm lựa chọn xử lý âm thanh trên ESP32-S3 để chức năng phát hiện và cảnh báo tại chỗ không phụ thuộc Internet. Xử lý tại biên giảm nhu cầu truyền âm thanh liên tục, nhưng bị giới hạn bởi bộ nhớ và thời gian tính toán. Vì vậy, kiến trúc ưu tiên mô hình gọn, phân loại theo tầng và truyền bản ghi sự kiện thay cho luồng âm thanh thô [2], [3].')
figure('architecture.png','Hình 1. Kiến trúc thiết kế CrySense. Nguồn: nhóm nghiên cứu tự xây dựng.')
p('Thiết bị nhận âm thanh và số đo môi trường, thực hiện suy luận, xác nhận sự kiện và kích hoạt cảnh báo. BLE, kết nối không dây công suất thấp, phục vụ ghép nối và cấu hình ban đầu. Wi-Fi đưa bản ghi sự kiện đến dịch vụ đồng bộ; dịch vụ phân phối thông báo đến các tài khoản có quyền xem hồ sơ trẻ.')
p('Ứng dụng lưu dữ liệu cần thiết trong cơ sở dữ liệu cục bộ để người dùng xem lịch sử và nhập nhật ký khi mạng gián đoạn. Khi kết nối phục hồi, các thay đổi được đồng bộ theo mã bản ghi. Việc nhận thông báo từ xa phụ thuộc kết nối và dịch vụ phân phối; cảnh báo tại chỗ có luồng xử lý độc lập.')
h('2.1.1. Nội dung một bản ghi sự kiện')
p('Mỗi sự kiện có mã duy nhất, mã thiết bị, hồ sơ trẻ được gán, thời điểm thu nhận, phiên bản mô hình, điểm phát hiện khóc, nhóm nhãn tham khảo và mức tin cậy. Dữ liệu môi trường đi kèm thời điểm đo; thông tin xác nhận gồm người phản hồi, thời điểm và nội dung kiểm tra. Nếu đồng hồ chưa đồng bộ, sự kiện được đánh dấu để tránh diễn giải sai trình tự.')
h('2.1.2. Xử lý gián đoạn')
p('Hàng đợi trên thiết bị có giới hạn và ghi rõ khi đầy; thiết bị không âm thầm bỏ dữ liệu. Mỗi lần gửi lại giữ nguyên mã sự kiện để máy chủ chống trùng. Lỗi micro hoặc chuỗi mẫu âm thanh bị đứt làm hủy cửa sổ đang xử lý. Khi chưa nhận được số đo môi trường mới, ứng dụng hiển thị thời điểm đo gần nhất và không coi dữ liệu cũ là trạng thái hiện tại.')

# PAGE 5
page('2 Phần cứng và nguồn')
h('2.2. Thiết kế phần cứng và bố trí thiết bị')
p('Cấu hình nâng cấp đề xuất dùng ESP32-S3-DevKitC N16R8, micro INMP441, SHT31 và khối loa MAX98357A. SHT31 đo nhiệt độ và độ ẩm qua I2C; sai số điển hình của chip theo điều kiện hãng công bố là ±0,2 °C và ±2%RH [10]. Sai số của toàn thiết bị cần đối chiếu dụng cụ tham chiếu sau lắp ráp.')
figure('hardware.png','Hình 2. Phần cứng đề xuất với SHT31. Nguồn: nhóm nghiên cứu.',width=12.8)
p('SHT31 lấy mẫu mỗi 2 giây, lọc trung bình 5 mẫu, gắn thời gian đo và đánh dấu cũ sau 30 giây. Cấu hình âm thanh tham chiếu giữ BCLK13, WS12, MIC11, AMP14 [6]. Bố trí cảm biến cách nguồn nhiệt, micro tách loa; chân I2C và bộ nhớ được chốt theo bo thực tế.')
table(['Hạng mục dự toán','SL','Thành tiền (đồng)'],[
('ESP32-S3-DevKitC N16R8','1','192.660'),
('INMP441 + MAX98357A + loa 4Ω/3W','1 bộ','45.000 + 40.000 + 25.000'),
('Module SHT31 nhiệt độ và độ ẩm','1','80.000'),
('Adapter 5V/2A','1','34.000'),
('Nguồn dự phòng 5V và dây chuyển','1 bộ','250.000 (phân bổ)'),
('PCB, đầu nối, dây, linh kiện bảo vệ','1 bộ','160.000 (phân bổ)'),
('Vỏ, gá lắp và gia công','1 bộ','200.000 (phân bổ)'),
('Lắp ráp, hiệu chỉnh và kiểm thử','1 gói','250.000 (phân bổ)'),
('Cộng linh kiện và các gói công việc','','1.276.660'),
('Dự phòng, vận chuyển và chênh lệch giá','','223.340'),
('Tổng ngân sách đề xuất','','1.500.000')
],[9.1,1.4,5.5],3,'Phân bổ ngân sách nguyên mẫu hoàn thiện','Bốn dòng đầu theo giá tham khảo [11]; phần còn lại là ngân sách phân bổ của nhóm.')
p('Tổng ngân sách 1.500.000 đồng cho một nguyên mẫu, gồm nguồn dự phòng, vỏ và công hoàn thiện. Các khoản phân bổ chưa phải báo giá hoặc chi phí đã thanh toán. Khi mua cần xác nhận thuế, tình trạng hàng và cấu hình nguồn; chi phí dịch vụ định kỳ được lập riêng.')

# PAGE 6
page('2 AI hai tầng')
h('2.3. Thiết kế AI hai tầng và phương pháp xử lý âm thanh')
p('Âm thanh được chuẩn hóa mono 16 kHz. Tầng 1 xét cửa sổ một giây để phân biệt khóc và không khóc. Cấu hình khởi đầu dùng mô hình gọn kế thừa một phần YAMNet; YAMNet là mô hình phân loại âm thanh dựa trên tích chập tách theo chiều sâu [4]. Ngưỡng được chọn trên tập xác thực, không điều chỉnh theo kết quả kiểm tra cuối.')
figure('ai_flow.png','Hình 3. Luồng AI hai tầng theo thiết kế. Nguồn: nhóm nghiên cứu tự xây dựng.')
p('Một sự kiện được xác nhận khi có ít nhất hai cửa sổ khóc trong ba cửa sổ gần nhất. Cảnh báo tại chỗ được phát ngay sau xác nhận; thiết bị không chờ tầng phân loại hoàn tất. Sau ba cửa sổ không khóc liên tiếp, hệ thống cho phép tạo sự kiện mới. Quy tắc này cần kiểm tra trên luồng liên tục vì có thể bỏ qua tiếng khóc ngắn.')
p('Tầng 2 dùng đoạn âm thanh năm giây và đặc trưng MFCC, hệ số cepstral biểu diễn phổ âm theo thang mel, để phân loại bốn nhóm nhãn: đói, đau bụng, cô đơn/sợ hãi và mệt/khó chịu. Các nhãn phản ánh cách gán nhãn bộ dữ liệu; không khẳng định trạng thái bên trong của trẻ. Nếu thiếu âm thanh hợp lệ hoặc độ tin cậy dưới ngưỡng xác thực, kết quả là chưa đủ tin cậy.')
p('Nhóm so sánh MFCC với phổ log-mel và lựa chọn bằng macro-F1 cùng khả năng đáp ứng bộ nhớ. Mô hình được lượng tử hóa INT8, biểu diễn số nguyên 8 bit, với dữ liệu hiệu chuẩn lấy từ tập huấn luyện [5]. Bộ tiền xử lý, nhãn, ngưỡng và mô hình phải đóng gói cùng phiên bản. Khi loa nội bộ hoạt động, âm thanh tương ứng được loại khỏi suy luận để hạn chế tự kích hoạt.')
p('Phương pháp chia tập ưu tiên theo trẻ hoặc phiên thu khi có định danh. Nếu chỉ suy nhóm nguồn từ tên tệp, báo cáo phải nêu giới hạn đó. Dữ liệu tăng cường chỉ sinh trong tập huấn luyện; các đoạn cắt cùng bản ghi không được phân tán sang nhiều tập. Tập xác thực dùng chọn cấu hình; tập kiểm tra được giữ cho đánh giá cuối.')

# PAGE 7
page('2 Ứng dụng và ngữ cảnh')
h('2.4. Ứng dụng và quy trình chăm sóc có phản hồi')
p('Ứng dụng tổ chức dữ liệu theo hồ sơ trẻ và thiết bị được gán. Màn hình theo dõi hiển thị thời điểm phát hiện, nhóm nhãn tham khảo, mức tin cậy, trạng thái kết nối và số đo môi trường. Nhật ký ghi lần bú, giấc ngủ, thao tác chăm sóc và người nhập; dữ liệu do người dùng xác nhận được phân biệt với kết quả tự động.')
figure('care_flow.png','Hình 4. Luồng chăm sóc và phản hồi dự kiến. Nguồn: nhóm nghiên cứu tự xây dựng.')
p('Gợi ý kiểm tra kết hợp nhãn âm thanh, thời điểm bú/ngủ và SHT31 theo quy tắc giải thích được. Người dùng đặt khoảng nhiệt độ/độ ẩm; cảnh báo vượt ngưỡng chỉ xác nhận sau 3 lượt đo hợp lệ, với độ trễ hồi phục cấu hình để hạn chế dao động. Số đo cũ hoặc lỗi không tham gia gợi ý. Thêm cảm biến chưa chứng minh làm tăng độ chính xác phân loại âm thanh; giá trị tăng thêm được kiểm tra bằng so sánh có và không có ngữ cảnh.')
h('2.4.1. Cá nhân hóa và nhắc lịch')
p('Cá nhân hóa dự kiến thống kê các khoảng bú và ngủ từ nhật ký đã xác nhận, cho phép người chăm sóc chọn giai đoạn dữ liệu và sửa lịch nhắc. Khi chưa đủ lịch sử, dùng lịch do người dùng đặt. Nhóm không suy ra tính cách từ tiếng khóc hoặc coi mọi lần xác nhận của người dùng là nhãn y khoa để tự động huấn luyện lại mô hình.')
h('2.4.2. Phối hợp nhiều người chăm sóc')
p('Chủ hồ sơ cấp quyền xem, ghi nhật ký hoặc quản lý chia sẻ. Cảnh báo có trạng thái đã gửi, đã nhận và đã xác nhận; các trạng thái này không được gộp thành một. Nếu quá thời gian cấu hình mà chưa có xác nhận, dịch vụ dự kiến gửi đến người dự phòng. Khi có nhiều người phản hồi, ứng dụng giữ lịch sử và tránh tạo nhiều sự kiện cho cùng một lần báo khóc.')
h('2.5. Bảo vệ dữ liệu trong thiết kế')
p('Chỉ đồng bộ dữ liệu cần thiết, xác thực thiết bị và tài khoản, mã hóa kết nối, hỗ trợ thu hồi quyền và xóa hồ sơ. Mặc định không gửi liên tục âm thanh thô. Việc thu âm riêng để nghiên cứu cần sự đồng ý phù hợp; dữ liệu minh chứng phải loại thông tin nhận diện trước khi đưa vào báo cáo.')

# PAGE 8
page('3 Dữ liệu và chế tạo')
h('3. THỰC HIỆN, CHẾ TẠO VÀ KIỂM TRA',1)
h('3.1. Chuẩn bị dữ liệu và cấu hình đối chứng')
p('Dữ liệu tham chiếu hiện có gồm 432 tệp phát hiện và 619 tệp phân loại sử dụng được [7], [8]. Kế hoạch nâng cấp ưu tiên bản ghi có nguồn, quyền sử dụng, định danh phiên thu và nhãn được đối chiếu. Kiểm tra tệp lỗi, trùng và chất lượng nhãn trước chia tập; mọi đoạn cắt của cùng một nguồn phải ở cùng tập.')
table(['Tác vụ','Hiện có','Mục tiêu mới','Chia tập dự kiến'],[
('Phát hiện khóc',432,'5.000','3.500 / 750 / 750'),
('Phân loại bốn nhóm',619,'4.000','2.800 / 600 / 600')
],[5.2,2.1,3.1,5.6],4,'Dữ liệu tham chiếu và chỉ tiêu mở rộng chưa thu thập','Hiện có theo [7], [8]; mục tiêu do nhóm đề xuất. Chia tập: huấn luyện / xác thực / kiểm tra.')
figure('data_expansion.png','Hình 5. Kế hoạch mở rộng dữ liệu nguồn. Nguồn: nhóm nghiên cứu; màu vàng là mục tiêu.',width=15)
p('Mục tiêu phát hiện gồm 2.000 bản ghi khóc và 3.000 bản ghi không khóc, phủ tiếng nói, cười, nhạc, quạt và im lặng. Mục tiêu phân loại là 1.000 bản ghi mỗi nhóm, ưu tiên ít nhất 50 phiên thu phân biệt nếu điều kiện cho phép. Chia theo trẻ hoặc phiên thu, với tỷ lệ gần 70/15/15; tỷ lệ chính xác phụ thuộc kích thước nhóm nguồn. Hai tác vụ có thể dùng chung bản ghi nên không cộng thành 9.000 nguồn độc lập.')
p('Quy mô mới chưa được thu thập và không bảo đảm tự động tăng chất lượng. Nhóm dự kiến học đường cong theo 25%, 50%, 75% và 100% dữ liệu huấn luyện trên cùng tập xác thực; chỉ vẽ điểm số sau khi chạy. Dữ liệu gắn ngữ cảnh phải thu đồng thời âm thanh, SHT31 và nhật ký, có đồng ý phù hợp.')
h('3.2. Trình tự chế tạo và hồ sơ quá trình')
p('Các bước gồm kiểm tra thu âm và nguồn, tích hợp hai tầng, lắp SHT31, hoàn thiện kết nối rồi thử đầu cuối. Mỗi vòng lưu vấn đề, thay đổi, phiên bản và kết luận; khi đổi cấu hình phải chạy lại phép đo liên quan. Nhật ký, ảnh nguyên mẫu và đóng góp thành viên được ghi khi thực hiện; phần này chưa gán ngày chế tạo hoặc ảnh minh chứng giả định.')

# PAGE 9
page('3 Huấn luyện và tích hợp')
h('3.3. Huấn luyện và lựa chọn mô hình')
p('Đối chứng đơn giản cho phát hiện là cấu hình dùng ngưỡng năng lượng âm; đối chứng cho phân loại là luôn dự đoán lớp phổ biến nhất trong tập huấn luyện. Các mô hình học máy được so sánh trên cùng bản chia tập. Kết quả của đối chứng năng lượng sẽ được bổ sung sau khi chạy; không coi tính nhạy với âm lượng là khả năng nhận biết tiếng khóc.')
p('Nhóm chọn kiến trúc và thời điểm dừng theo tập xác thực, lưu cấu hình, seed và lịch sử huấn luyện. Với phát hiện, ngưỡng phải cân bằng bỏ sót và báo nhầm; với bốn nhóm, macro-F1 giúp quan sát các lớp ít mẫu. Sau khi cố định mô hình và ngưỡng, chạy đánh giá cuối trên tập kiểm tra. Nếu dùng các kết quả đã xem để tiếp tục sửa mô hình, cần một tập kiểm tra mới cho kết luận cuối.')
table(['Thành phần','Cấu hình tham chiếu','Nội dung phải giữ đồng bộ'],[
('Tầng phát hiện','YAMNet prefix4; 34.817 tham số; cửa sổ 1 giây; ngưỡng 0,60.','Mono 16 kHz; log-mel 98 × 64; tensor và ngưỡng INT8.'),
('Tầng phân loại','Mô hình gọn dùng MFCC; 4.444 tham số; cửa sổ 5 giây.','20 hệ số × 309 khung; bốn nhãn và thứ tự mã lớp.'),
('Xác nhận sự kiện','Hai trong ba cửa sổ; tái kích hoạt sau ba cửa sổ không khóc.','Quy tắc, phiên bản và thời điểm bắt đầu sự kiện.'),
('Đóng gói nhúng','TFLite INT8 và cấu hình tiền xử lý.','Mã băm mô hình; phiên bản firmware; phép kiểm tra tương đương đặc trưng.')
],[3.4,6.4,6.2],5,'Cấu hình tham chiếu dùng xây dựng phương án tích hợp','Cấu hình xuất mô hình và hồ sơ tích hợp của dự án [6]–[8].')
p('Phương án nâng chất lượng bổ sung nhiễu thực theo nhiều tỷ lệ tín hiệu/nhiễu, dịch thời gian và che vùng phổ trong tập huấn luyện; dùng trọng số lớp để xử lý mất cân bằng. Các mẫu báo nhầm được rà nhãn rồi bổ sung vào vòng phát triển, không lấy từ tập kiểm tra cuối. Thử tối đa ba seed để xem độ ổn định; đánh giá INT8 lại sau mỗi lần đổi mô hình hoặc tiền xử lý.')
h('3.4. Kiểm tra tích hợp trên thiết bị')
p('Trước khi đo đầu cuối, cùng một đoạn âm được đưa qua tiền xử lý trên máy tính và trên thiết bị để kiểm tra sai lệch đặc trưng, hình dạng tensor và thứ tự nhãn. Kích thước tệp mô hình không đại diện cho tổng RAM: còn có vùng tensor, bộ đệm âm thanh, hàng đợi và tác vụ kết nối. Với mô hình tầng 2 cần năm giây âm thanh, nhóm phải đo ảnh hưởng của bộ đệm đến RAM và độ trễ.')
p('Các phép đo trên bo gồm thời gian thu và xử lý một cửa sổ, thời gian suy luận từng tầng, RAM còn lại và lỗi thu âm. Build thành công chỉ xác nhận khả năng biên dịch; kết luận chạy được cần log và ảnh của đúng thiết bị. Cấu hình hai tầng hoàn chỉnh được chấp nhận khi không làm gián đoạn đường cảnh báo sớm của tầng 1.')

# PAGE 10
page('3 Kịch bản đánh giá AI')
h('3.5. Kịch bản số liệu minh họa cho đánh giá AI')
p('Để trình bày đầy đủ cách phân tích phiên bản mở rộng, nhóm xây dựng kịch bản giả định gồm 750 mẫu phát hiện và 600 mẫu phân loại. Đây là số liệu minh họa [12], không phải kết quả chạy mô hình hoặc thử nghiệm đã thực hiện; không trích từ metrics.json. Các chỉ số dưới đây được tính trực tiếp từ Hình 6 để bảo đảm nhất quán.')
figure('confusion.png','Hình 6. Hai ma trận giả định minh họa ở quy mô 750 và 600 mẫu. Nguồn: kịch bản MH-AI [12].',width=16)
p(f'Ở ma trận phát hiện, 450 mẫu không khóc gồm 420 đúng và 30 báo nhầm; 300 mẫu khóc gồm 285 đúng và 15 bỏ sót. Accuracy = 705/750 = {vn(EXD["accuracy"]*100)}%; precision lớp khóc = 285/315 = {vn(EXD["precision"][1]*100)}%; recall = 285/300 = {vn(EXD["recall"][1]*100)}%; F1 = {vn(EXD["f1"][1],4)}. Tỷ lệ dương tính giả là 30/450 = 6,67%, khác với báo nhầm theo giờ.')
p(f'Ở ma trận bốn nhóm, mỗi hàng có 150 mẫu; số đúng là 130 + 129 + 127 + 130 = 516/600. Accuracy và balanced accuracy đều {vn(EXC["accuracy"]*100)}%; macro-F1 = {vn(EXC["macro_f1"],4)}. F1 của nhóm A, B, C, D lần lượt là '+ '; '.join(vn(x,4) for x in EXC['f1']) + '. Các nhãn vẫn là gợi ý kiểm tra, không xác lập nguyên nhân lâm sàng.')
p('Precision phản ánh tỷ lệ dự đoán dương đúng; recall phản ánh tỷ lệ mẫu dương được tìm thấy. F1 là trung bình điều hòa của hai tỷ lệ; macro-F1 lấy trung bình đều giữa các lớp. Quy mô lớn trong hình là giả định thiết kế, chưa chứng minh độ chính xác hoặc khả năng khái quát thực tế.')

# PAGE 11
page('3 Kiểm tra đầu cuối')
h('3.6. Bảng kiểm thử với số liệu giả định minh họa')
p('Bảng 6 điền đầy đủ một kịch bản minh họa cho cách báo cáo, không phải biên bản thử nghiệm. Các mã MH-01 đến MH-06 nhận diện giả định trong [12], không đại diện cho log, ảnh hoặc phép đo trên phần cứng. Khi thực hiện thử nghiệm, nhóm dùng đúng biểu mẫu này và thay bằng kết quả thực cùng minh chứng tương ứng.')
table(['Phép kiểm tra và số lần','Đầu ra cần ghi','Số liệu giả định và mã kịch bản'],[
('Khoảng cách 0,5/1/2 m × 3 mức nhiễu; 20 sự kiện/điều kiện.','180 sự kiện; recall sự kiện; độ trễ trung vị và P95.','MH-01: 171/180 phát hiện; recall 95,00%; trung vị 2,8 s; P95 4,6 s.'),
('Nền không khóc; 8 giờ gồm nói, cười, nhạc, quạt.','Số báo nhầm, thời lượng hợp lệ và báo nhầm/giờ.','MH-02: 4 báo nhầm/8 giờ = 0,50 lần/giờ.'),
('Vận hành liên tục 8 giờ.','Reset, mất mẫu, heap nhỏ nhất; thời gian suy luận.','MH-03: 0 reset; 0 lỗi mất mẫu; heap ≥ 68 KiB; tầng 1 trung vị 54 ms.'),
('SHT31; 3 mức 24/28/32 °C và 45/60/75%RH; 30 cặp/mức.','90 cặp đo; MAE và sai số tuyệt đối lớn nhất.','MH-04: MAE 0,18 °C và 1,6%RH; lớn nhất 0,42 °C và 2,9%RH.'),
('Mất mạng/phục hồi 20 lần; 10 sự kiện/lần.','Số tạo, nhận, thiếu/trùng; thời gian đồng bộ sau phục hồi.','MH-05: tạo/nhận 200/200; thiếu/trùng 0/0; trung vị 12 s; lớn nhất 30 s.'),
('Nhật ký, nhắc lịch, chia sẻ; 20 ca/chức năng.','Đúng hồ sơ, thời gian, quyền truy cập và xác nhận.','MH-06: 60/60 ca phù hợp; 0 truy cập sai quyền; sai lệch lịch ≤ 5 s.')
],[5.1,5.1,5.8],6,'Kết quả giả định minh họa cho các phép kiểm thử','Kịch bản minh họa [12]; tất cả số trong bảng là giả định, chưa có log đo thực.')
p('Độ trễ tính từ lúc bắt đầu khóc đến cảnh báo; P95 là mức mà 95% thời gian không vượt quá. MAE là trung bình sai số tuyệt đối so với giá trị tham chiếu. Ba cặp điều kiện SHT31 và độ chính xác tham chiếu là giả định, không phải mô tả một phòng thử hay thiết bị chuẩn đã có.')
p('Khi kiểm chứng thực tế, bổ sung ca rút cảm biến, dữ liệu cũ, mất điện, hai người xác nhận đồng thời và thu hồi quyền. Đánh giá thêm tỷ lệ sự kiện được trả nhãn và tác động của ngữ cảnh; không suy từ bảng minh họa rằng các chức năng đã vận hành thành công.')

# PAGE 12
page('4 Kết quả và kết luận')
h('4. KẾT QUẢ, KẾT LUẬN VÀ KHẢ NĂNG ỨNG DỤNG',1)
h('4.1. Kết quả và đối chiếu mục tiêu')
p('CrySense hướng đến một luồng thống nhất từ âm thanh, SHT31, AI tại biên đến cảnh báo và phản hồi. Hình 7 đối chiếu kịch bản minh họa với mục tiêu thiết kế. Cả hai nhóm cột đều chưa phải kết quả đo mới; nhóm cột màu xanh được tính từ ma trận giả định của Hình 6, còn nhóm màu vàng là yêu cầu ở Bảng 2.')
figure('performance_targets.png','Hình 7. Kịch bản giả định và mục tiêu thiết kế. Nguồn: MH-AI [12]; chưa đo thực tế.')
p(f'Trong kịch bản giả định, recall phát hiện là {vn(EXD["recall"][1]*100)}%, precision {vn(EXD["precision"][1]*100)}%; accuracy bốn nhóm {vn(EXC["accuracy"]*100)}% và macro-F1 {vn(EXC["macro_f1"],4)}. Các số minh họa nằm trên hoặc bằng mục tiêu; điều này chỉ thể hiện tính nhất quán của ví dụ, không chứng minh mô hình đã đạt các mức đó. Khi đo thật phải báo cáo cả trường hợp chưa đủ tin cậy.')
h('4.2. Đóng góp và tính sáng tạo của phương án')
p('Thiết kế tách đường phát hiện sớm khỏi phân loại, ghép ngữ cảnh môi trường với nhật ký và tạo vòng phản hồi giữa nhiều người chăm sóc. Hiệu quả của từng phần được kiểm chứng bằng cấu hình đối chứng: mô hình cơ sở, bổ sung dữ liệu/nhiễu, INT8 và thêm ngữ cảnh. Mỗi thay đổi cần số đo trên cùng phép thử trước khi kết luận có cải thiện.')
h('4.3. Kết luận theo bằng chứng')
p('Phương án đã xác định cấu hình, ngân sách và cách đánh giá từng chức năng. Bộ số liệu minh họa cho phép kiểm tra cách tính và trình bày; chưa đủ cơ sở kết luận chất lượng thực tế của sản phẩm. Kết luận nghiệm thu cần dựa trên dữ liệu độc lập, log phần cứng và kết quả đầu cuối được thu sau khi hoàn thiện nguyên mẫu.')

# PAGE 13
page('4 Ứng dụng và phát triển')
h('4.4. Khả năng ứng dụng')
p('CrySense hướng đến hỗ trợ theo dõi tại phòng ở và chia sẻ thông tin khi nhiều người cùng chăm sóc một trẻ. Sự kiện có thời gian, lịch sử phản hồi và lịch nhắc giúp tổ chức thông tin cho người dùng. Hiệu quả sử dụng cần đánh giá bằng khả năng hoàn thành thao tác, mức dễ hiểu của cảnh báo và phản hồi có ghi nhận, không chỉ bằng chỉ số mô hình.')
p('Trong học tập, dự án kết nối xử lý tín hiệu, học máy, hệ thống nhúng, truyền thông và ứng dụng. Giá trị kỹ thuật nằm ở tiêu chí đo, đối chứng và giải thích sai số. Ngân sách 1.500.000 đồng ở Bảng 3 dành cho một nguyên mẫu có cảm biến, nguồn dự phòng, vỏ, công hoàn thiện và dự phòng chi phí; chưa phải giá bán hoặc số tiền đã chi. Dịch vụ định kỳ và bảo trì được lập riêng khi triển khai.')
h('4.5. Giới hạn của nghiên cứu')
p('Các ma trận lớn và Bảng 6 là kịch bản giả định, chưa có dữ liệu thực nghiệm tương ứng. Dữ liệu tham chiếu [7], [8] còn ít và mất cân bằng; chưa xác nhận độc lập theo trẻ ở mọi nguồn. Nhãn có thể phụ thuộc hoàn cảnh thu, nên phân loại không xác lập quan hệ nhân quả. Bộ kiểm tra mới cần phủ im lặng, tiếng cười và nhiễu sinh hoạt trước khi khái quát sang phòng ở.')
p('Thử phát lại qua loa khác thu trực tiếp tiếng khóc; mức âm, khoảng cách và tiếng nền ảnh hưởng đầu vào. Tỷ lệ dương tính giả theo cửa sổ không phản ánh đầy đủ báo nhầm theo thời gian. Xác nhận nhiều cửa sổ giảm sự kiện thoáng qua nhưng có thể tăng độ trễ hoặc bỏ sót tiếng khóc ngắn; cần báo cáo đồng thời các mặt này.')
p('Nhật ký không đầy đủ và số đo môi trường cũ có thể làm gợi ý kém phù hợp. Phản hồi người dùng chưa xác nhận chuyên môn không được coi là sự thật về sức khỏe. Độ trễ thông báo từ xa còn phụ thuộc mạng, dịch vụ và hệ điều hành; chỉ phần xử lý tại chỗ được thiết kế hoạt động độc lập với Internet.')
h('4.6. Hướng hoàn thiện')
p('Giai đoạn tiếp theo ưu tiên bổ sung dữ liệu độc lập, xác minh nguồn và nhãn, rồi đánh giá lại mô hình với bộ kiểm tra được giữ riêng. Sau đó hoàn thiện hai tầng trên bo, đo RAM và thời gian thực thi, bổ sung môi trường và chạy các ca gián đoạn. Chỉ khi đường sự kiện ổn định mới mở rộng cá nhân hóa và chia sẻ đến nhiều người.')
p('Thử nghiệm người dùng quy mô nhỏ chỉ thực hiện sau khi xác định tiêu chí, cách đồng ý tham gia và bảo vệ dữ liệu. Nhóm thu phản hồi về thao tác và độ dễ hiểu, chưa dùng để tuyên bố hiệu quả sức khỏe. Kết quả từng giai đoạn là căn cứ điều chỉnh thiết kế, thay vì mở rộng tính năng khi các yêu cầu cơ bản còn chưa đạt.')

# PAGE 14
page('Tài liệu tham khảo')
h('TÀI LIỆU THAM KHẢO',1)
p('Nguồn trực tuyến và giá được đối chiếu ngày 06/11/2026; tên liên kết mở đến trang gốc. Hồ sơ [6]–[8] là minh chứng nội bộ. Giá niêm yết không phải chứng từ mua; trạng thái hàng và điều kiện thuế cần xác nhận khi đặt.')
refs=[
('[1]','Wolke D, Bilgin A, Samara M. Systematic Review and Meta-Analysis: Fussing and Crying Durations and Prevalence of Colic in Infants. J Pediatr. 2017;185:55–61.e4. DOI: 10.1016/j.jpeds.2017.02.020.','https://pubmed.ncbi.nlm.nih.gov/28385295/'),
('[2]','Espressif Systems. ESP32-S3 Product Overview.','https://www.espressif.com/en/products/socs/esp32-s3'),
('[3]','Google AI Edge. LiteRT for Microcontrollers.','https://developers.google.com/edge/litert/microcontrollers/overview'),
('[4]','TensorFlow Models. YAMNet, mã nguồn và mô hình nền.','https://github.com/tensorflow/models/tree/master/research/audioset/yamnet'),
('[5]','Google AI Edge. Post-training integer quantization.','https://developers.google.com/edge/litert/conversion/tensorflow/quantization/post_training_integer_quant'),
('[6]','Nhóm nghiên cứu. Hồ sơ tích hợp 30/10/2026: RECALL_INTEGRATION.md, cry_integration.json và build_validation.json.',''),
('[7]','Nhóm nghiên cứu. Detector 20261030T051258_000545Z: REPORT.md, metrics.json, split_counts.csv và dự đoán INT8.',''),
('[8]','Nhóm nghiên cứu. Bốn nhóm 20261029T173658_011411Z: REPORT.md, metrics.json, split_distribution.csv và class_mapping.json.',''),
('[9]','Nhóm nghiên cứu. Kế hoạch mở rộng dữ liệu âm thanh. Nguồn và giấy phép của từng bộ mới chưa chốt; không suy từ số mẫu giả định thành dữ liệu đã thu thập.',''),
('[10]','Sensirion. SHT31-DIS-B và Datasheet SHT3x-DIS v7, 12/2022. Thông số điển hình theo điều kiện công bố.','https://sensirion.com/products/catalog/SHT31-DIS-B')]
for num,text,url in refs:
    q=p(num+' '+text)
    q.paragraph_format.first_line_indent=Cm(0)
    q.alignment=WD_ALIGN_PARAGRAPH.LEFT
    if url:
        q.add_run(' '); link(q,'Nguồn trực tuyến',url)
p('[11] Nguồn giá tham khảo cho bốn dòng đầu Bảng 3. Nguồn dự phòng, PCB, vỏ, công lắp và dự phòng chi phí là khoản phân bổ ngân sách; chưa có báo giá hoặc chứng từ thanh toán.')
price_sources=[
('Thegioiic, ESP32-S3-DevKitC N16R8: 192.660 đồng.','https://www.thegioiic.com/san-pham/mach-wifi?prid=13685'),
('Hshop, INMP441: 45.000 đồng.','https://hshop.vn/cam-bien-am-thanh-inmp441-i2s-omnidirectional-microphone'),
('Hshop, MAX98357A: 40.000 đồng.','https://hshop.vn/mach-khuech-dai-am-thanh-max98357a-i2s-digital-audio-to-class-d-amplifier-3w'),
('Điện Tử Tuyết Nga, SHT31: 80.000 đồng.','https://dientutuyetnga.com/products/sht31-cam-bien-do-am-nhiet-do'),
('Điện Tử Tương Lai, loa 4Ω/3W: 25.000 đồng.','https://dientutuonglai.com/loa-4ohm-3w.html'),
('Nshop, adapter 5V/2A: 34.000 đồng.','https://nshopvn.com/product/nguon-adapter-5v-2a-2/')]
for label,url in price_sources:
    q=p(); q.paragraph_format.first_line_indent=Cm(0); q.alignment=WD_ALIGN_PARAGRAPH.LEFT
    link(q,label,url)
p('[12] MH-AI và MH-01–MH-06. Bộ số liệu giả định minh họa do trợ lý soạn thảo tạo để điền mẫu theo yêu cầu. Không phải dữ liệu quan sát, log phần cứng hoặc đầu ra huấn luyện; chỉ số ma trận được tính lại từ số đếm giả định.')

# PAGE 15
page('Phụ lục minh chứng')
h('PHỤ LỤC MINH CHỨNG',1)
h('A. Quy ước truy vết')
p('Mỗi lần thử dùng một mã và lưu ngày giờ, người thực hiện bằng mã thành viên, phiên bản thiết bị, firmware, mô hình, ứng dụng, cấu hình, đầu vào và kết quả. Nhật ký gốc được lưu ngoài báo cáo; phụ lục ghi tên minh chứng để đối chiếu. Khi ẩn danh, không đưa tên trường, học sinh hoặc giáo viên vào tệp nộp.')
table(['Nội dung cần chứng minh','Hồ sơ cần có','Trạng thái tài liệu'],[
('Phiên bản được kiểm tra','Ảnh nguyên mẫu; mã bo; hash mô hình; bản firmware và ứng dụng.','Đặc tả đã có; bản tích hợp mới chưa nghiệm thu.'),
('Dữ liệu và nhãn','Nguồn, quyền sử dụng; bản kê; nhóm nguồn; lịch sử loại dữ liệu.','Quy mô mở rộng là mục tiêu; quyền dùng nguồn mới chưa xác nhận.'),
('Huấn luyện và đánh giá AI','Cấu hình; lịch sử; dự đoán từng mẫu; đối chứng; ma trận nhầm lẫn.','Hình 6 dùng MH-AI; hồ sơ [7], [8] là bản tham chiếu khác.'),
('Thiết bị và cảnh báo','Log RAM, thời gian; đoạn ghi; mã sự kiện; phép thử liên tục.','MH-01–MH-04 là giả định; chưa có log đo tương ứng.'),
('Ứng dụng và đồng bộ','Ca kiểm tra; ảnh giao diện; quyền; xác nhận và gửi lại sự kiện.','MH-05–MH-06 là giả định; chưa có biên bản nghiệm thu.'),
('Chi phí và đóng góp','Dự toán Bảng 3; chứng từ; nhật ký; mã thành viên và phần việc.','Ngân sách 1.500.000 đồng; chi thực tế và đóng góp chưa xác nhận.')
],[4.2,6.5,5.3],7,'Danh mục truy vết minh chứng','Nhóm nghiên cứu xây dựng để đối chiếu với kết quả báo cáo.')
h('B. Ví dụ mô tả một phép kiểm tra')
p('Mã MH-04; loại hồ sơ: giả định minh họa, không gán ngày đo. Điều kiện: ba cặp 24 °C/45%RH, 28 °C/60%RH, 32 °C/75%RH, mỗi cặp 30 quan sát giả định. MAE minh họa: 0,18 °C và 1,6%RH. Giá trị tham chiếu chưa gắn với dụng cụ chuẩn thật; ví dụ này chỉ chỉ ra nội dung cần ghi khi thực hiện phép thử.')
h('C. Xác nhận trước khi nộp')
p('Trước khi nộp, đối chiếu lĩnh vực đăng ký và thay các kịch bản giả định bằng số đo có minh chứng. Kiểm tra nguồn dữ liệu, chi phí thực tế, phiên bản và đóng góp. Những tính năng chưa kiểm chứng giữ ở mức thiết kế hoặc hướng phát triển. Sau khi thay số liệu và hình ảnh, kiểm tra lại giới hạn 15 trang kể cả bìa và phụ lục.')

# Remove inherited theme fonts and decorative borders from every style/run.
# Word otherwise gives theme fonts precedence for heading text.
for el in [doc.styles.element, doc._element]:
    for rfonts in el.iter(qn('w:rFonts')):
        for a in list(rfonts.attrib):
            if 'theme' in a.lower(): del rfonts.attrib[a]
        for a in ['ascii','hAnsi','eastAsia','cs']:
            rfonts.set(qn('w:'+a),'Times New Roman')
    for border in list(el.iter(qn('w:pBdr'))):
        border.getparent().remove(border)
for style_name in ['Normal','Title','Subtitle','Heading 1','Heading 2','Heading 3','Caption']:
    st=doc.styles[style_name]
    szcs=st.element.get_or_add_rPr().find(qn('w:szCs'))
    if szcs is not None: szcs.set(qn('w:val'), '36' if style_name=='Title' else '26')
doc.save(OUT)
manifest={'output':str(OUT),'pages_planned':page_index,'figure_count':7,'table_count':7,
          'baseline_sources':[str(DET/'metrics.json'),str(EMO/'metrics.json')],
          'page_size':'A4','font':'Times New Roman','size_pt':13,
          'placeholder_count':sum(p.text.count('[Cần bổ sung') for p in doc.paragraphs)+sum(c.text.count('[Cần bổ sung') for t in doc.tables for row in t.rows for c in row.cells)}
(WORK/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
(WORK/'price_sources.json').write_text(json.dumps({'checked_on':'2026-11-06','prices':price_sources,'quoted_subtotal_vnd':416660,'allowance_vnd':860000,'subtotal_vnd':1276660,'contingency_and_delivery_vnd':223340,'budget_vnd':1500000},ensure_ascii=False,indent=2),encoding='utf-8')
(WORK/'illustrative_scenario.json').write_text(json.dumps({'provenance':'Hypothetical reporting example authored by assistant. Not observed, measured or obtained by training.','detector_matrix':EXAMPLE_DETECTOR,'class_matrix':EXAMPLE_CLASSES,'detector_metrics':EXD,'class_metrics':EXC,'table6':'MH-01 through MH-06: assumed reporting examples, no underlying measurement logs.'},ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(manifest,ensure_ascii=True,indent=2))
