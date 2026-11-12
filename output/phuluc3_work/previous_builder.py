from pathlib import Path
import json, math, re, hashlib
from PIL import Image, ImageDraw, ImageFont
from docx import Document
from docx.shared import Cm, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT

ROOT = Path(__file__).resolve().parents[2]
WORK = Path(__file__).resolve().parent
FIG = WORK / 'figures'
FIG.mkdir(exist_ok=True)
OUT = ROOT / 'output' / 'CrySense_Bao_cao_Phu_luc_3.docx'
DET = ROOT / 'baby-cry-dection/output_v4_transfer/20261030T051258_000545Z'
EMO = ROOT / 'baby-emotion/output_v3_4class/20261029T173658_011411Z'
dm = json.loads((DET/'metrics.json').read_text(encoding='utf-8'))
em = json.loads((EMO/'metrics.json').read_text(encoding='utf-8'))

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
    box(d,(20,360,430,540),'Cảm biến môi trường\nNhiệt độ và độ ẩm')
    box(d,(650,170,1150,390),'ESP32-S3\nThu nhận và xử lý',bold=True)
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

    im,d=canvas(790)
    f=font(47,True)
    d.text((650,15),'Nhãn dự đoán',font=f,fill=INK)
    x0,y0,w,h=680,170,430,245
    d.text((710,100),'Không khóc',font=font(45),fill=INK)
    d.text((1200,100),'Khóc',font=font(45),fill=INK)
    d.text((35,270),'Thực tế không khóc',font=font(47),fill=INK)
    d.text((35,520),'Thực tế khóc',font=font(47),fill=INK)
    for r,row in enumerate([[31,7],[7,22]]):
        for c,v in enumerate(row):
            xy=(x0+c*w,y0+r*h,x0+(c+1)*w,y0+(r+1)*h)
            box(d,xy,str(v),size=90,fill='#d9e7ed' if r==c else '#f0f0f0',bold=True)
    d.text((300,710),'67 mẫu kiểm tra   |   Ngưỡng 0,60   |   Mô hình INT8',font=font(45),fill=INK)
    im.save(FIG/'confusion.png')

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
p('Lĩnh vực dự thi: [Cần bổ sung theo hồ sơ đăng ký]',False,WD_ALIGN_PARAGRAPH.CENTER)
for _ in range(5): p()
p('Báo cáo theo cấu trúc Phụ lục 3',False,WD_ALIGN_PARAGRAPH.CENTER)
p('Thời điểm hoàn thiện: [Cần bổ sung tháng và năm]',False,WD_ALIGN_PARAGRAPH.CENTER)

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
('Phát hiện khóc','Recall ≥ 90%; precision ≥ 80% trên tập kiểm tra độc lập.','Nêu cỡ mẫu, TP, FP, FN và ma trận nhầm lẫn.'),
('Phân loại bốn nhóm','Macro-F1 ≥ 0,60; báo cáo đủ từng lớp và trạng thái chưa tin cậy.','So với dự đoán lớp phổ biến nhất trên cùng tập kiểm tra.'),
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
p('Khối trung tâm là ESP32-S3, có Wi-Fi và Bluetooth LE theo tài liệu nhà sản xuất [2]. Micro INMP441 cung cấp âm thanh số qua I2S. Khối môi trường đo nhiệt độ và độ ẩm phòng; mẫu cảm biến, giao tiếp và sai số được bổ sung theo linh kiện thực tế trước thử nghiệm. Khối cảnh báo gồm bộ phát âm hoặc đèn; khối nguồn được chọn theo nhu cầu hoạt động liên tục.')
figure('hardware.png','Hình 2. Sơ đồ khối phần cứng dự kiến. Nguồn: nhóm nghiên cứu tự xây dựng.')
p('Với cấu hình âm thanh tham chiếu, BCLK dùng GPIO13, WS dùng GPIO12, ngõ dữ liệu micro dùng GPIO11 và ngõ dữ liệu phát âm dùng GPIO14 [6]. Khi thay đổi bo mạch, nhóm đối chiếu lại sơ đồ chân và mức điện áp. Tên module, dung lượng flash và PSRAM phải được xác định từ thiết bị thực tế trước khi chốt bộ nhớ cho hai mô hình.')
table(['Hạng mục','Số lượng','Thành tiền và chứng từ'],[
('Bo ESP32-S3 và micro INMP441','1 bộ','[Cần bổ sung giá mua và nguồn]'),
('Cảm biến nhiệt độ và độ ẩm','1','[Cần bổ sung mã linh kiện và giá]'),
('Khối cảnh báo và linh kiện phụ','1 bộ','[Cần bổ sung cấu hình và giá]'),
('Nguồn, dây nối và vỏ bảo vệ','1 bộ','[Cần bổ sung giá và chứng từ]'),
('Tổng chi phí nguyên mẫu','1 bộ','[Cần bổ sung tổng chi phí, đơn vị đồng]')
],[7.3,2,6.7],3,'Danh mục và chi phí nguyên mẫu cần xác nhận','Danh mục thiết kế của nhóm; giá chỉ ghi theo chứng từ hoặc báo giá có ngày.')
p('Bố trí dự kiến giữ micro thông thoáng, tách khỏi loa và nguồn nhiễu; dây, nguồn và vỏ được cố định ngoài tầm với của trẻ. Cảm biến môi trường tránh sát linh kiện tỏa nhiệt. Mức âm cảnh báo, vị trí đặt và thời lượng dùng pin cần được đo, không suy ra từ thông số danh định.')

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
p('Gợi ý kiểm tra dựa trên quy tắc có thể giải thích. Chẳng hạn, nhãn liên quan đến đói và khoảng thời gian từ lần bú gần nhất được trình bày cùng nhau để người chăm sóc xem xét. Số đo môi trường ngoài khoảng do người dùng cấu hình làm xuất hiện gợi ý kiểm tra điều kiện phòng. Khi thiếu nhật ký hoặc dữ liệu đã cũ, ứng dụng thông báo thiếu ngữ cảnh và không tự điền giả định.')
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
p('Nhóm dùng các bộ tệp huấn luyện tham chiếu của dự án để xác lập đường cơ sở. Bản kê dữ liệu lưu đường dẫn tương đối, nhãn, thời lượng, mã nhóm nguồn, tập được gán và lý do loại. Bước kiểm tra gồm khả năng đọc, tần số lấy mẫu, bản trùng và tính phù hợp của nhãn. Nguồn xuất xứ và quyền sử dụng từng bộ dữ liệu phải được xác nhận trước khi công bố hoặc phân phối.')
table(['Tác vụ hoặc nhãn','Huấn luyện','Xác thực','Kiểm tra'],[
('Phát hiện khóc và không khóc',286,79,67),
('Bốn nhóm tiếng khóc tổng cộng',370,124,125),
('Đau bụng',58,22,19),
('Đói',225,78,79),
('Cô đơn hoặc sợ hãi',26,11,6),
('Mệt hoặc khó chịu',61,13,21)
],[7.6,2.8,2.8,2.8],4,'Phân bố số bản ghi trong các lần chạy tham chiếu','Bản kê chia tập của hai lần chạy ngày 30/10 và 29/10/2026 [7], [8].')
p('Tác vụ phát hiện có 432 tệp sử dụng được. Tác vụ bốn nhóm sử dụng 619 trong 1.593 tệp khảo sát ban đầu; 974 tệp còn lại không được đưa vào bộ chia tập của lần chạy này. Lý do loại cần đối chiếu bản kiểm tra dữ liệu trước khi tổng hợp. Các con số trong Bảng 4 là số tệp bản ghi, không phải số trẻ, gia đình hoặc cửa sổ âm thanh độc lập.')
p('Bộ phát hiện tham chiếu thiếu mẫu im lặng ở tập xác thực và thiếu cả im lặng lẫn tiếng cười ở tập kiểm tra. Bộ bốn nhóm mất cân bằng, đặc biệt lớp đói có nhiều mẫu hơn các lớp còn lại. Việc suy nhóm nguồn từ tên tệp chưa bảo đảm độc lập theo trẻ. Vì vậy, số liệu này chỉ dùng làm đường cơ sở cho phép kiểm chứng mở rộng.')
h('3.2. Trình tự chế tạo và hồ sơ quá trình')
p('Quy trình hoàn thiện gồm lắp khối thu âm và nguồn; kiểm tra tín hiệu; tích hợp tầng phát hiện; tích hợp tầng phân loại; bổ sung môi trường và kết nối; sau cùng kiểm thử ứng dụng đầu cuối. Mỗi vòng lưu phiên bản, vấn đề, thay đổi, phép đo và kết luận. Ngày thực hiện, ảnh nguyên mẫu và phân công được bổ sung từ nhật ký thực tế: [Cần bổ sung nhật ký chế tạo và đóng góp thành viên].')
p('Khi thay đổi phần cứng hoặc mô hình, nhóm chạy lại phép kiểm tra có liên quan. Các ảnh chế tạo phải cho thấy đúng phiên bản đánh giá, không chứa mặt người và không dùng hình thiết kế để thay cho ảnh sản phẩm đã làm.')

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
h('3.4. Kiểm tra tích hợp trên thiết bị')
p('Trước khi đo đầu cuối, cùng một đoạn âm được đưa qua tiền xử lý trên máy tính và trên thiết bị để kiểm tra sai lệch đặc trưng, hình dạng tensor và thứ tự nhãn. Kích thước tệp mô hình không đại diện cho tổng RAM: còn có vùng tensor, bộ đệm âm thanh, hàng đợi và tác vụ kết nối. Với mô hình tầng 2 cần năm giây âm thanh, nhóm phải đo ảnh hưởng của bộ đệm đến RAM và độ trễ.')
p('Các phép đo trên bo gồm thời gian thu và xử lý một cửa sổ, thời gian suy luận từng tầng, RAM còn lại và lỗi thu âm. Build thành công chỉ xác nhận khả năng biên dịch; kết luận chạy được cần log và ảnh của đúng thiết bị. Cấu hình hai tầng hoàn chỉnh được chấp nhận khi không làm gián đoạn đường cảnh báo sớm của tầng 1.')

# PAGE 10
page('3 Kết quả AI tham chiếu')
h('3.5. Kết quả AI trên tập dữ liệu tham chiếu')
p('Các số liệu sau được lấy từ hồ sơ đánh giá đã lưu của dự án, dùng làm đường cơ sở trên máy tính. Chúng không đại diện cho hiệu năng của toàn bộ thiết bị, ứng dụng hoặc khả năng nhận biết nhu cầu thực tế của trẻ. Tầng phát hiện sử dụng bản INT8 với ngưỡng 0,60, trên 67 mẫu kiểm tra gồm 29 mẫu khóc và 38 mẫu không khóc [7].')
figure('confusion.png','Hình 5. Ma trận nhầm lẫn tầng phát hiện tham chiếu. Nguồn: metrics.json của lần chạy [7].',width=13.8)
p('Precision là tỷ lệ mẫu khóc đúng trong các mẫu được báo khóc; recall là tỷ lệ mẫu khóc được phát hiện trong tổng mẫu khóc thực tế. F1 tổng hợp hai chỉ số bằng trung bình điều hòa; macro-F1 lấy trung bình F1 các lớp với trọng số bằng nhau. Balanced accuracy là trung bình recall các lớp; P95 là mức độ trễ mà 95% phép đo không vượt quá.')
p('Mô hình nhận đúng 22/29 mẫu khóc và 31/38 mẫu không khóc; có 7 mẫu báo nhầm và 7 mẫu bỏ sót. Precision, recall và F1 của lớp khóc đều là 75,86%; accuracy là 79,10%. Tỷ lệ dương tính giả trên các mẫu không khóc là 18,42%. Tỷ lệ này không tương đương số cảnh báo nhầm mỗi giờ và chưa bao gồm tác động của quy tắc hai trong ba cửa sổ.')
p('Ở tác vụ bốn nhóm, bản INT8 đạt accuracy 64,00%, macro-F1 0,5071 và balanced accuracy 0,4940 trên 125 mẫu kiểm tra. Bản Keras và TFLite float32 có macro-F1 0,5037. Đối chứng dự đoán lớp phổ biến nhất có macro-F1 0,1936 [8]. Kết quả cho thấy mô hình học được thông tin vượt đối chứng đơn giản trên bộ chia tập này; chất lượng chưa đồng đều giữa các lớp.')
p('F1 từng nhóm của bản INT8 lần lượt là: đau bụng 0,8333; đói 0,7342; cô đơn/sợ hãi 0,2000; mệt/khó chịu 0,2609. Tệp phát hiện giảm từ 140.672 byte ở float32 xuống 56.912 byte ở INT8; tệp phân loại giảm từ 21.232 xuống 15.544 byte [7], [8]. Đây là dung lượng tệp, chưa phản ánh tổng RAM khi chạy.')
p('Kết quả hiện có chưa đạt mục tiêu thiết kế mới ở Bảng 2. Hướng cải tiến là bổ sung nguồn độc lập, cân bằng nhãn, đánh giá trên âm thanh liên tục và kiểm tra bản nhúng. Các lần đánh giá tiếp theo cần truy vết cùng phiên bản mô hình, ngưỡng và bộ dữ liệu để so sánh có ý nghĩa.')

# PAGE 11
page('3 Kiểm tra đầu cuối')
h('3.6. Quy trình kiểm tra đầu cuối và biểu mẫu kết quả')
p('Kế hoạch thử nghiệm phát âm thanh từ các bản ghi độc lập với dữ liệu phát triển, tại khoảng cách 0,5 m, 1 m và 2 m; ghi mức âm, hướng đặt và tiếng nền tại vị trí micro. Mỗi điều kiện có ít nhất 10 sự kiện khóc. Thử tiếng nói, tiếng cười, âm nhạc, vật va chạm và quạt để quan sát báo nhầm. Đây là thử nghiệm phát lại; không đồng nhất với đánh giá tại gia đình.')
p('Độ trễ tại chỗ tính từ thời điểm bắt đầu sự kiện khóc đã gán nhãn đến lúc cảnh báo phát. Một cảnh báo được ghép với một sự kiện theo quy tắc chốt trước; báo lặp và sự kiện không ghép được được ghi riêng. Đo nền liên tục ít nhất 2 giờ; chạy ổn định ít nhất 8 giờ. Độ trễ từ xa đo riêng, kèm điều kiện mạng và trạng thái điện thoại.')
table(['Phép kiểm tra và số lần','Đầu ra cần ghi','Kết quả và minh chứng'],[
('Khoảng cách và nhiễu; ≥ 10 sự kiện mỗi điều kiện','Số sự kiện, recall theo sự kiện, độ trễ trung vị và P95.','[Cần bổ sung số đo, log và mã phép thử]'),
('Nền không khóc; ≥ 2 giờ','Số báo nhầm, thời lượng hợp lệ, báo nhầm/giờ.','[Cần bổ sung số đo và đoạn ghi]'),
('Thiết bị chạy ≥ 8 giờ','RAM, số reset, lỗi micro, hàng đợi và thời gian xử lý.','[Cần bổ sung log trên bo]'),
('Mất mạng và phục hồi; 10 lần','Sự kiện tạo, nhận, thiếu, trùng; thời gian đồng bộ.','[Cần bổ sung biên bản và log]'),
('Nhật ký, lịch nhắc, chia sẻ; ≥ 5 ca mỗi chức năng','Đúng giờ; đúng hồ sơ; quyền truy cập; người nhận và xác nhận.','[Cần bổ sung kết quả từng ca]')
],[5.1,5.5,5.4],6,'Biểu mẫu ghi kết quả kiểm chứng phiên bản tích hợp','Nhóm nghiên cứu xây dựng; các ô đánh dấu chưa phải kết quả đo.')
p('Các ca ứng dụng phải gồm thiếu nhật ký, số đo môi trường cũ, nhập sai giờ, nhiều người cùng xác nhận, thu hồi quyền, khởi động lại và đồng bộ lặp. Với cá nhân hóa, dùng nhật ký mẫu có kết quả tính tay để kiểm tra thống kê; sau đó mới đánh giá mức hữu ích với người dùng có đồng ý tham gia. Ảnh màn hình minh chứng: [Cần bổ sung giao diện đúng phiên bản thử nghiệm].')

# PAGE 12
page('4 Kết quả và kết luận')
h('4. KẾT QUẢ, KẾT LUẬN VÀ KHẢ NĂNG ỨNG DỤNG',1)
h('4.1. Kết quả và đối chiếu mục tiêu')
p('Phương án CrySense tổ chức một luồng thống nhất từ thu âm, nhận diện tại biên, cảnh báo đến ghi nhận phản hồi trên ứng dụng. Kết quả AI tham chiếu cung cấp căn cứ lựa chọn mô hình gọn và phương pháp đánh giá. Mức hoàn thiện của phiên bản tích hợp được xác định bằng các phép kiểm tra ở mục 3.6, không suy ra từ sơ đồ hoặc số chức năng dự kiến.')
p('Về phát hiện khóc, recall và precision tham chiếu đều đạt 75,86%, thấp hơn mục tiêu 90% và 80%. Với phân loại bốn nhóm, macro-F1 0,5071 thấp hơn mục tiêu 0,60. Hai tác vụ cần được cải tiến trước khi coi là đạt mục tiêu thiết kế. Kết quả nén bốn nhóm chưa cho thấy giảm macro-F1 trên tập tham chiếu, nhưng vẫn cần đo tài nguyên và thời gian thực thi trên ESP32-S3.')
p('Về cảnh báo và kết nối, chỉ tiêu độ trễ, báo nhầm/giờ, chạy liên tục, mất mạng và đồng bộ chờ số đo của phiên bản tích hợp. Kết quả tổng hợp: [Cần bổ sung bảng đối chiếu mục tiêu với kết quả đầu cuối, phiên bản và biên bản tương ứng]. Chức năng cá nhân hóa, nhắc lịch và chia sẻ được nghiệm thu bằng các ca kiểm tra có đầu vào và đầu ra mong đợi rõ ràng.')
h('4.2. Đóng góp và tính sáng tạo của phương án')
p('Thứ nhất, hai tầng AI tách nhiệm vụ phát hiện khỏi phân loại, giúp thiết kế đường cảnh báo sớm mà không chờ đủ đoạn âm cho phân loại. Thứ hai, kết quả được gắn với thời điểm đo môi trường và nhật ký, để người chăm sóc hiểu ngữ cảnh của gợi ý. Thứ ba, xác nhận và phản hồi tạo lịch sử thống nhất giữa các người chăm sóc, hỗ trợ rà soát báo nhầm và hoàn thiện sản phẩm.')
p('Các điểm trên là đóng góp ở mức thiết kế và tích hợp. Để chứng minh giá trị tăng thêm, nhóm cần so sánh với cấu hình chỉ dùng âm thanh, cùng điều kiện thử và cùng tiêu chí. Mô hình nền, thư viện và dữ liệu kế thừa được ghi nguồn; đóng góp của nhóm tập trung ở cấu hình tác vụ, xử lý sự kiện, tích hợp và kiểm chứng.')
h('4.3. Kết luận theo bằng chứng')
p('Đánh giá tham chiếu cho thấy có cơ sở tiếp tục phát triển mô hình âm thanh gọn cho CrySense. Chưa đủ bằng chứng để khẳng định hệ thống hoàn chỉnh nhận diện chính xác nguyên nhân khóc hoặc vận hành tin cậy trong mọi gia đình. Kết luận cuối về khả năng ứng dụng được cập nhật sau khi hoàn thành phép đo đầu cuối và đối chiếu các yêu cầu thiết kế.')

# PAGE 13
page('4 Ứng dụng và phát triển')
h('4.4. Khả năng ứng dụng')
p('CrySense hướng đến hỗ trợ theo dõi tại phòng ở và chia sẻ thông tin khi nhiều người cùng chăm sóc một trẻ. Sự kiện có thời gian, lịch sử phản hồi và lịch nhắc giúp tổ chức thông tin cho người dùng. Hiệu quả sử dụng cần đánh giá bằng khả năng hoàn thành thao tác, mức dễ hiểu của cảnh báo và phản hồi có ghi nhận, không chỉ bằng chỉ số mô hình.')
p('Trong học tập, dự án kết nối kiến thức xử lý tín hiệu, học máy, hệ thống nhúng, truyền thông và phát triển ứng dụng. Giá trị khoa học kỹ thuật nằm ở việc đặt tiêu chí đo, thiết kế đối chứng và giải thích sai số. Chi phí nguyên mẫu được tính theo Bảng 3, chưa phải giá bán; đánh giá triển khai cần tính thêm vỏ, lắp ráp, dịch vụ, bảo trì và thay thế linh kiện.')
h('4.5. Giới hạn của nghiên cứu')
p('Dữ liệu tham chiếu còn ít và mất cân bằng; chưa xác nhận tính độc lập theo trẻ ở mọi nguồn. Nhãn nguyên nhân có thể phụ thuộc cách gán nhãn và hoàn cảnh thu, nên kết quả phân loại không xác lập quan hệ nhân quả. Việc thiếu im lặng và tiếng cười trong tập kiểm tra phát hiện làm giới hạn khả năng khái quát sang môi trường phòng ở.')
p('Thử phát lại qua loa khác thu trực tiếp tiếng khóc; mức âm, khoảng cách và tiếng nền ảnh hưởng đầu vào. Tỷ lệ dương tính giả theo cửa sổ không phản ánh đầy đủ báo nhầm theo thời gian. Xác nhận nhiều cửa sổ giảm sự kiện thoáng qua nhưng có thể tăng độ trễ hoặc bỏ sót tiếng khóc ngắn; cần báo cáo đồng thời các mặt này.')
p('Nhật ký không đầy đủ và số đo môi trường cũ có thể làm gợi ý kém phù hợp. Phản hồi người dùng chưa xác nhận chuyên môn không được coi là sự thật về sức khỏe. Độ trễ thông báo từ xa còn phụ thuộc mạng, dịch vụ và hệ điều hành; chỉ phần xử lý tại chỗ được thiết kế hoạt động độc lập với Internet.')
h('4.6. Hướng hoàn thiện')
p('Giai đoạn tiếp theo ưu tiên bổ sung dữ liệu độc lập, xác minh nguồn và nhãn, rồi đánh giá lại mô hình với bộ kiểm tra được giữ riêng. Sau đó hoàn thiện hai tầng trên bo, đo RAM và thời gian thực thi, bổ sung môi trường và chạy các ca gián đoạn. Chỉ khi đường sự kiện ổn định mới mở rộng cá nhân hóa và chia sẻ đến nhiều người.')
p('Thử nghiệm người dùng quy mô nhỏ chỉ thực hiện sau khi xác định tiêu chí, cách đồng ý tham gia và bảo vệ dữ liệu. Nhóm thu phản hồi về thao tác và độ dễ hiểu, chưa dùng để tuyên bố hiệu quả sức khỏe. Kết quả từng giai đoạn là căn cứ điều chỉnh thiết kế, thay vì mở rộng tính năng khi các yêu cầu cơ bản còn chưa đạt.')

# PAGE 14
page('Tài liệu tham khảo')
h('TÀI LIỆU THAM KHẢO',1)
p('Các nguồn trực tuyến được đối chiếu ngày 06/11/2026. Tài liệu nội bộ [6]–[8] chỉ là minh chứng kỹ thuật của dự án, không thay thế nguồn gốc hoặc giấy phép của dữ liệu đầu vào. Các đường dẫn dưới đây phục vụ tra cứu tài liệu tham khảo.')
refs=[
('[1]','Wolke D, Bilgin A, Samara M. Systematic Review and Meta-Analysis: Fussing and Crying Durations and Prevalence of Colic in Infants. The Journal of Pediatrics. 2017;185:55–61.e4. DOI: 10.1016/j.jpeds.2017.02.020.','https://pubmed.ncbi.nlm.nih.gov/28385295/'),
('[2]','Espressif Systems. ESP32-S3 Product Overview. Nguồn về năng lực xử lý và kết nối của dòng chip; cấu hình bộ nhớ của bo cụ thể phải xác nhận riêng.','https://www.espressif.com/en/products/socs/esp32-s3'),
('[3]','Google AI Edge. LiteRT for Microcontrollers. Tài liệu về triển khai mô hình trên vi điều khiển; dự án sử dụng công cụ TensorFlow Lite Micro tương ứng.','https://developers.google.com/edge/litert/microcontrollers/overview'),
('[4]','TensorFlow Models. YAMNet. Mã nguồn và mô hình âm thanh nền; chỉ chuyển giao phần mạng gọn, không đưa toàn bộ YAMNet lên thiết bị. Thông báo nguồn và giấy phép được giữ theo gói mô hình.','https://github.com/tensorflow/models/tree/master/research/audioset/yamnet'),
('[5]','Google AI Edge. Post-training integer quantization. Tài liệu phương pháp lượng tử hóa số nguyên sau huấn luyện và dữ liệu hiệu chuẩn.','https://developers.google.com/edge/litert/conversion/tensorflow/quantization/post_training_integer_quant'),
('[6]','Nhóm nghiên cứu. Hồ sơ tích hợp thiết bị. RECALL_INTEGRATION.md, cry_integration.json và build_validation.json; cấu hình tham chiếu ngày 30/10/2026.',''),
('[7]','Nhóm nghiên cứu. Hồ sơ tầng phát hiện, lần chạy 20261030T051258_000545Z. REPORT.md, metrics.json, split_counts.csv, run_config.json và test_predictions_int8.csv.',''),
('[8]','Nhóm nghiên cứu. Hồ sơ bốn nhóm tiếng khóc, lần chạy 20261029T173658_011411Z. REPORT.md, metrics.json, split_distribution.csv, class_mapping.json và cấu hình tiền xử lý.',''),
('[9]','Nguồn các bộ âm thanh và điều kiện sử dụng: [Cần bổ sung tác giả hoặc đơn vị phát hành, tên bộ dữ liệu, URL gốc, phiên bản và giấy phép; đối chiếu từng nguồn trong bản kê].','')]
for num,text,url in refs:
    q=p(num+' '+text)
    q.paragraph_format.first_line_indent=Cm(0)
    q.alignment=WD_ALIGN_PARAGRAPH.LEFT
    if url:
        q=p(url); q.paragraph_format.first_line_indent=Cm(0)
        q.paragraph_format.space_after=Pt(6)
        for run in q.runs: run.font.size=Pt(13)

# PAGE 15
page('Phụ lục minh chứng')
h('PHỤ LỤC MINH CHỨNG',1)
h('A. Quy ước truy vết')
p('Mỗi lần thử dùng một mã và lưu ngày giờ, người thực hiện bằng mã thành viên, phiên bản thiết bị, firmware, mô hình, ứng dụng, cấu hình, đầu vào và kết quả. Nhật ký gốc được lưu ngoài báo cáo; phụ lục ghi tên minh chứng để đối chiếu. Khi ẩn danh, không đưa tên trường, học sinh hoặc giáo viên vào tệp nộp.')
table(['Nội dung cần chứng minh','Hồ sơ cần có','Thông tin cần hoàn thiện'],[
('Phiên bản được kiểm tra','Ảnh nguyên mẫu; mã bo; hash mô hình; bản firmware và ứng dụng.','[Cần bổ sung mã phiên bản và vị trí lưu]'),
('Dữ liệu và nhãn','Nguồn, quyền sử dụng; bản kê; nhóm nguồn; lịch sử loại dữ liệu.','[Cần bổ sung nguồn và giấy phép]'),
('Huấn luyện và đánh giá AI','Cấu hình; lịch sử; dự đoán từng mẫu; đối chứng; ma trận nhầm lẫn.','[Cần bổ sung bộ đánh giá cuối]'),
('Thiết bị và cảnh báo','Log RAM, thời gian; đoạn ghi; mã sự kiện; phép thử liên tục.','[Cần bổ sung biên bản trên bo]'),
('Ứng dụng và đồng bộ','Ca kiểm tra; ảnh giao diện; quyền; xác nhận và gửi lại sự kiện.','[Cần bổ sung kết quả chức năng]'),
('Chi phí và đóng góp','Chứng từ; nhật ký; mã thành viên và phần việc thực hiện.','[Cần bổ sung nhật ký và chứng từ]')
],[4.2,6.5,5.3],7,'Danh mục truy vết minh chứng','Nhóm nghiên cứu xây dựng để đối chiếu với kết quả báo cáo.')
h('B. Biểu mẫu ghi một lần thử')
p('Mã phép thử: [Cần bổ sung]. Ngày và điều kiện: [Cần bổ sung]. Phiên bản thiết bị, mô hình và ứng dụng: [Cần bổ sung]. Đầu vào hoặc mã bản ghi: [Cần bổ sung]. Kết quả mong đợi, số đo và đơn vị: [Cần bổ sung]. Sai lệch, xử lý và kết luận: [Cần bổ sung]. Tệp minh chứng: [Cần bổ sung].')
h('C. Xác nhận trước khi nộp')
p('Điền lĩnh vực, thời gian, nguồn dữ liệu, chi phí và kết quả còn thiếu; kiểm tra tính thống nhất của phiên bản. Nếu tính năng chưa được kiểm chứng, giữ cách diễn đạt là thiết kế hoặc hướng phát triển. Kiểm tra lại toàn bộ số trang sau khi chèn số liệu và hình ảnh, bảo đảm không quá 15 trang kể cả bìa và phụ lục.')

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
manifest={'output':str(OUT),'pages_planned':page_index,'figure_count':5,'table_count':7,
          'baseline_sources':[str(DET/'metrics.json'),str(EMO/'metrics.json')],
          'page_size':'A4','font':'Times New Roman','size_pt':13,
          'placeholder_count':sum(p.text.count('[Cần bổ sung') for p in doc.paragraphs)+sum(c.text.count('[Cần bổ sung') for t in doc.tables for row in t.rows for c in row.cells)}
(WORK/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(manifest,ensure_ascii=True,indent=2))
