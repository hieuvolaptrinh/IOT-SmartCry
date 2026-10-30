from pathlib import Path
from docx import Document
from docx.shared import Cm, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn

OUT = Path(__file__).resolve().parents[1] / 'CrySense_Buoi_1_Tong_quan_va_Chuan_bi.docx'
doc = Document()
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21), Cm(29.7)
sec.top_margin, sec.bottom_margin = Cm(1.7), Cm(1.6)
sec.left_margin, sec.right_margin = Cm(1.8), Cm(1.8)
sec.footer_distance = Cm(.7)
for name in ['Normal', 'Title', 'Subtitle', 'Heading 1', 'Heading 2', 'Heading 3']:
    s = doc.styles[name]
    s.font.name = 'Arial'
    s.font.color.rgb = RGBColor(0, 0, 0)
    s.element.get_or_add_rPr().rFonts.set(qn('w:eastAsia'), 'Arial')
    for border in list(s.element.iter(qn('w:pBdr'))):
        border.getparent().remove(border)
    for spacing in list(s.element.get_or_add_rPr().findall(qn('w:spacing'))):
        spacing.getparent().remove(spacing)
    for attr in ['asciiTheme', 'hAnsiTheme', 'eastAsiaTheme', 'cstheme']:
        s.element.get_or_add_rPr().rFonts.attrib.pop(qn('w:' + attr), None)
normal = doc.styles['Normal']
normal.font.size = Pt(11)
normal.paragraph_format.space_after = Pt(6)
normal.paragraph_format.line_spacing = 1.08
for name, size in [('Title', 23), ('Heading 1', 16), ('Heading 2', 12)]:
    s = doc.styles[name]
    s.font.size = Pt(size)
    s.font.bold = True
    s.paragraph_format.space_before = Pt(10 if name != 'Title' else 0)
    s.paragraph_format.space_after = Pt(7)
doc.styles['Subtitle'].font.size = Pt(11)
doc.styles['Subtitle'].font.italic = True
doc.styles['Subtitle'].paragraph_format.space_after = Pt(10)
code_style = doc.styles.add_style('Command', 1)
code_style.font.name = 'Consolas'
code_style.font.size = Pt(10)
code_style.font.color.rgb = RGBColor(0, 0, 0)
code_style.paragraph_format.left_indent = Cm(.3)
code_style.paragraph_format.space_after = Pt(5)
code_style.paragraph_format.line_spacing = 1.0

def p(text='', boldlead=None, style=None):
    x = doc.add_paragraph(style=style)
    if boldlead and text.startswith(boldlead):
        x.add_run(boldlead).bold = True
        x.add_run(text[len(boldlead):])
    else:
        x.add_run(text)
    return x

def h(text, level=1):
    return doc.add_heading(text, level=level)

def commands(*lines):
    x = p('\n'.join(lines), style='Command')
    x.paragraph_format.keep_together = True
    return x

def table(headers, rows, widths, size=10.5):
    t = doc.add_table(rows=1, cols=len(headers))
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    for col, w in zip(t.columns, widths):
        col.width = Cm(w)
    for i, label in enumerate(headers):
        t.rows[0].cells[i].text = label
    for row in rows:
        cells = t.add_row().cells
        for c, txt in zip(cells, row):
            c.text = txt
    pr = t._tbl.tblPr
    borders = OxmlElement('w:tblBorders')
    for edge in ['top','left','bottom','right','insideH','insideV']:
        e = OxmlElement('w:' + edge)
        for k, v in [('val','single'),('sz','4'),('color','D9D9D9')]:
            e.set(qn('w:'+k), v)
        borders.append(e)
    pr.append(borders)
    for ri, row in enumerate(t.rows):
        trpr = row._tr.get_or_add_trPr()
        trpr.append(OxmlElement('w:cantSplit'))
        if ri == 0:
            trpr.append(OxmlElement('w:tblHeader'))
        for ci, cell in enumerate(row.cells):
            cell.width = Cm(widths[ci])
            cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
            tcpr = cell._tc.get_or_add_tcPr()
            margins = OxmlElement('w:tcMar')
            for side in ['top','left','bottom','right']:
                e = OxmlElement('w:'+side)
                e.set(qn('w:w'), '95')
                e.set(qn('w:type'), 'dxa')
                margins.append(e)
            tcpr.append(margins)
            shade = OxmlElement('w:shd')
            shade.set(qn('w:fill'), '173D50' if ri == 0 else ('F1F5F7' if ri % 2 else 'FFFFFF'))
            tcpr.append(shade)
            for para in cell.paragraphs:
                para.paragraph_format.space_after = Pt(2)
                para.paragraph_format.line_spacing = 1.04
                for run in para.runs:
                    run.font.size = Pt(size)
                    if ri == 0:
                        run.bold = True
                        run.font.color.rgb = RGBColor(255,255,255)
                    elif ci == 0:
                        run.bold = True
    p().paragraph_format.space_after = Pt(0)
    return t

def newpage():
    doc.add_page_break()

def link(label, url):
    x = doc.add_paragraph()
    x.paragraph_format.space_after = Pt(4)
    rel = x.part.relate_to(url, 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink', is_external=True)
    a = OxmlElement('w:hyperlink')
    a.set(qn('r:id'), rel)
    r = OxmlElement('w:r')
    rp = OxmlElement('w:rPr')
    color = OxmlElement('w:color'); color.set(qn('w:val'), '175E78'); rp.append(color)
    sz = OxmlElement('w:sz'); sz.set(qn('w:val'), '20'); rp.append(sz)
    r.append(rp)
    tx = OxmlElement('w:t'); tx.text = label; r.append(tx); a.append(r); x._p.append(a)

# Page 1
p('BUỔI 1\nTỔNG QUAN DỰ ÁN CRYSENSE', style='Title')
p('Tài liệu dành cho học viên đọc và tự tìm hiểu', style='Subtitle')
p('Sau Buổi 1, em cần tự giải thích CrySense bằng lời của mình, hiểu luồng hoạt động và chuẩn bị các công cụ để thực hành ở Buổi 2. Buổi này chưa yêu cầu giải thích sâu mô hình AI hoặc code.')
h('1 Nội dung cần nắm')
table(['Nội dung', 'Thông tin cần nắm'], [
('CrySense là gì', 'CrySense là hệ thống hỗ trợ phân tích tiếng khóc của trẻ. Hệ thống tiếp nhận âm thanh, xử lý dữ liệu và hiển thị kết quả trên ứng dụng để người chăm sóc tham khảo.'),
('Vấn đề cần giải quyết', 'Trẻ nhỏ chưa thể nói rõ nhu cầu. Tiếng khóc là tín hiệu quan trọng nhưng người chăm sóc có thể khó nhận biết nguyên nhân hoặc trạng thái của trẻ.'),
('Giải pháp', 'CrySense tiếp nhận tiếng khóc qua thiết bị, đưa âm thanh vào hệ thống phân tích, tạo kết quả nhận diện hoặc phân loại và gửi thông tin đến ứng dụng.'),
('Luồng hoạt động', 'Trẻ khóc → Thiết bị tiếp nhận âm thanh → Hệ thống xử lý → AI phân tích → Kết quả → Ứng dụng hiển thị → Người chăm sóc tham khảo.'),
('Ba thành phần chính', 'Thiết bị: tiếp nhận âm thanh.\nHệ thống xử lý/AI: phân tích dữ liệu âm thanh.\nỨng dụng: hiển thị kết quả cho người dùng.'),
('Giá trị', 'Hỗ trợ người chăm sóc theo dõi và hiểu tín hiệu tiếng khóc của trẻ thuận tiện hơn. Kết quả mang tính hỗ trợ, không thay thế chẩn đoán chuyên môn.'),
('Cần nhớ', 'Nói được CrySense là gì; vấn đề; người dùng; giải pháp; luồng hoạt động; giá trị. Buổi 1 chưa yêu cầu giải thích sâu model hoặc code.')
], [4.0, 13.4], 11)

# Page 2
newpage()
h('2 Bài tập sau Buổi 1')
p('Tự làm các bài tập dưới đây và mang phần chưa hiểu đến Buổi 2. BGK là viết tắt của ban giám khảo.')
table(['Bài tập', 'Yêu cầu', 'Mục đích'], [
('Bài 1\nTóm tắt dự án', 'Viết lại CrySense bằng lời của em trong khoảng 5–7 câu. Không chép nguyên văn tài liệu.', 'Hiểu bản chất dự án, không học thuộc.'),
('Bài 2\nVẽ flow', 'Tự vẽ lại: Trẻ khóc → Thiết bị → Xử lý/AI → Kết quả → App → Người chăm sóc. Dưới mỗi bước ghi một câu giải thích.', 'Hiểu luồng hoạt động.'),
('Bài 3\nPitch 2–3 phút', 'Tự quay video giới thiệu CrySense theo 4 ý: Problem → Solution → Flow → Value (Vấn đề → Giải pháp → Luồng hoạt động → Giá trị). Không đọc tài liệu trong lúc nói.', 'Luyện khả năng tự trình bày.'),
('Bài 4\nTự đặt câu hỏi', 'Viết ít nhất 5 câu hỏi mà em nghĩ BGK có thể hỏi về CrySense, kèm câu trả lời ngắn theo hiểu biết hiện tại.', 'Tập suy nghĩ theo góc nhìn BGK.'),
('Bài 5\nTìm hiểu thêm', 'Tự tìm hiểu: AI là gì? Nhận dạng/phân loại âm thanh là gì? Input và Output là gì? IoT là gì? Mỗi khái niệm ghi lại 2–3 câu bằng ngôn ngữ của em.', 'Chuẩn bị nền cho Buổi 2.'),
('Bài 6\nSo sánh giải pháp', 'Tìm 1 sản phẩm, nghiên cứu hoặc giải pháp liên quan đến theo dõi trẻ hoặc phân tích âm thanh. Ghi: giải pháp làm gì, giống CrySense ở đâu, khác ở đâu. Ghi rõ nguồn đã đọc.', 'Mở rộng hiểu biết, biết vị trí của dự án.'),
('Bài 7\nTự đánh giá', 'Ghi 3 điểm em đã hiểu rõ về CrySense và 3 điểm em vẫn chưa hiểu hoặc muốn hỏi thêm.', 'Giúp trainer biết phần cần giải thích ở buổi sau.')
], [3.3, 10.0, 4.1], 11)
p('Yêu cầu hoàn thành: Học viên có thể tự giải thích dự án bằng lời của mình và mang các câu hỏi/chỗ chưa hiểu đến Buổi 2.', boldlead='Yêu cầu hoàn thành:')

# Page 3
newpage()
h('3 Câu hỏi tự kiểm tra')
for i, text in enumerate([
'CrySense giải quyết vấn đề gì?',
'Ai là người sử dụng hoặc hưởng lợi từ CrySense?',
'Dữ liệu đầu vào của hệ thống là gì?',
'Hệ thống đưa kết quả đến người dùng bằng cách nào?',
'Thiết bị, AI và ứng dụng có vai trò khác nhau như thế nào?',
'Giá trị chính của CrySense là gì?',
'Nếu phải giới thiệu CrySense cho một người chưa biết dự án, em sẽ nói thế nào trong 30 giây?'
], 1):
    p(f'{i}. {text}')
h('4 Chuẩn bị công cụ cho Buổi 2')
p('Hướng dẫn dưới đây dành cho Windows 10/11 64 bit và dùng PowerShell để nhập lệnh. Nếu dùng macOS, Linux hoặc máy Windows ARM, em cần chọn đúng bộ cài và trao đổi với trainer về môi trường phù hợp.')
p('Git giúp quản lý phiên bản mã nguồn; Flutter dùng phát triển ứng dụng; Python dùng xử lý dữ liệu và làm việc với AI. Cài Git trước Flutter, sau đó cài Python. Chuẩn bị kết nối Internet và dung lượng trống để tải SDK.')
h('4.1 Cài đặt Git', 2)
p('1. Mở trang Git for Windows [1], chọn bộ cài x64 phù hợp và chạy file tải về. Có thể giữ cấu hình mặc định; bảo đảm Git dùng được từ dòng lệnh.')
p('2. Đóng rồi mở lại PowerShell. Kiểm tra:')
commands('git --version')
p('3. Cấu hình tên và email để ghi nhận người tạo commit. Thay các giá trị ví dụ bằng thông tin của em [2]:')
commands('git config --global user.name "Ten cua em"', 'git config --global user.email "email-cua-em@example.com"', 'git config --global --get user.name', 'git config --global --get user.email')
p('Đạt khi: Git hiển thị số phiên bản; tên và email cấu hình đúng. Git quản lý mã nguồn trên máy; tài khoản GitHub chỉ cần khi nhóm dùng GitHub.', boldlead='Đạt khi:')

# Page 4
newpage()
h('4.2 Cài đặt Flutter', 1)
p('Flutter SDK đã kèm Dart SDK. Phần dưới chuẩn bị môi trường chạy ứng dụng Android; xem hướng dẫn chính thức tại [3] và [4].')
h('Bước 1 Tải và giải nén SDK', 2)
p('Vào [3], chọn Windows và tải Flutter SDK kênh stable, hoặc phiên bản trainer chỉ định. Giải nén vào thư mục dễ truy cập, ví dụ C:\\src\\flutter; tránh đường dẫn có dấu, khoảng trắng hoặc cần quyền quản trị.')
h('Bước 2 Thêm Flutter vào PATH', 2)
p('Tìm “Edit environment variables for your account” từ Start. Chọn Path trong User variables → Edit → New; thêm C:\\src\\flutter\\bin nếu dùng đường dẫn ở trên. Giữ các mục Path đang có, bấm OK và mở lại PowerShell cùng trình soạn thảo.')
commands('flutter --version', 'dart --version', 'flutter doctor')
h('Bước 3 Thiết lập Android', 2)
p('Cài Android Studio từ liên kết trong [4]. Mở SDK Manager và cài Android SDK Platform theo hướng dẫn hiện hành; trong SDK Tools cài Build-Tools, Command-line Tools và Platform-Tools. Thêm Android Emulator nếu dùng máy ảo; cài NDK/CMake khi dự án hoặc hướng dẫn yêu cầu.')
p('Chạy lệnh dưới đây, đọc và chấp nhận các điều khoản phù hợp:')
commands('flutter doctor --android-licenses', 'flutter doctor')
p('Dùng Device Manager để tạo và khởi động máy ảo Android; hoặc kết nối điện thoại bằng USB, bật Developer options và USB debugging, xác nhận quyền trên điện thoại. Windows có thể cần driver USB của hãng.')
commands('flutter devices')
h('Bước 4 Chạy thử ứng dụng mẫu', 2)
p('Trong thư mục thực hành riêng, tạo ứng dụng mẫu rồi chọn thiết bị Android khi được hỏi [5]:')
commands('flutter create crysense_practice', 'cd crysense_practice', 'flutter run')
p('Đạt khi: Flutter/Dart hiển thị phiên bản, Android toolchain không còn lỗi cản trở, có thiết bị Android và ứng dụng mẫu mở được.', boldlead='Đạt khi:')
p('Nếu chỉ chạy Android, cảnh báo thiếu Visual Studio cho Windows desktop có thể để xử lý sau. VS Code là trình soạn thảo khác với Visual Studio; có thể dùng VS Code cùng extension Flutter để viết code.')

# Page 5
newpage()
h('4.3 Cài đặt Python')
p('Python dùng cho xử lý âm thanh, dữ liệu và AI. Với phần thực hành của CrySense, nên dùng Python 3.11 bản 64 bit: dự án đang dùng TensorFlow 2.18.1 và bản này có gói Windows x64 cho Python 3.11 [8].')
h('Bước 1 Cài trình quản lý Python', 2)
p('Mở python.org/downloads và cài Python Install Manager theo hướng dẫn Windows [6]. Mở lại PowerShell rồi cài, kiểm tra Python 3.11 bằng các lệnh:')
commands('py install 3.11', 'py -3.11 --version', 'py -3.11 -m pip --version')
p('Nếu máy đã có Python 3.11 và lệnh kiểm tra chạy được, có thể bỏ qua cài lại. Nếu “py install” không được nhận diện, xem mục lỗi thường gặp ở trang sau.')
h('Bước 2 Tạo môi trường thực hành riêng', 2)
p('Trong một thư mục thực hành mới, chạy các lệnh sau để tạo .venv. Môi trường ảo giúp tách thư viện giữa các dự án [7].')
commands('mkdir crysense_python_practice', 'cd crysense_python_practice', 'py -3.11 -m venv .venv', '.\\.venv\\Scripts\\python.exe -m pip install --upgrade pip')
p('Kiểm tra bằng cách gọi trực tiếp Python trong .venv; cách này không cần kích hoạt Activate.ps1:')
commands('.\\.venv\\Scripts\\python.exe --version', '.\\.venv\\Scripts\\python.exe -m pip --version', '.\\.venv\\Scripts\\python.exe -c "print(\'Hello CrySense\')"')
h('Bước 3 Chuẩn bị cho phần thực hành dự án', 2)
p('Khi trainer cung cấp mã nguồn và thư mục thực hành, tạo môi trường tại thư mục đó rồi cài thư viện từ đúng file requirements.txt:')
commands('.\\.venv\\Scripts\\python.exe -m pip install -r requirements.txt')
p('Lệnh trên chạy khi thư mục hiện tại có cả .venv và requirements.txt. Không cần cài TensorFlow hoặc huấn luyện mô hình ngay trong Buổi 1.')
p('Đạt khi: Python hiển thị phiên bản 3.11.x, pip trong .venv chạy được và lệnh in ra “Hello CrySense”.', boldlead='Đạt khi:')

# Page 6
newpage()
h('4.4 Kiểm tra trước Buổi 2')
p('Tự đánh dấu sau khi hoàn thành. Nếu gặp lỗi, ghi lại lệnh đã chạy và toàn bộ thông báo để trainer hỗ trợ.')
for text in [
'[  ] Giải thích được CrySense bằng lời của mình và hoàn thành 7 bài tập.',
'[  ] Git chạy được; tên và email đã cấu hình.',
'[  ] Flutter và Dart hiển thị phiên bản; đã chạy flutter doctor.',
'[  ] Có thiết bị Android được nhận diện và chạy được ứng dụng mẫu.',
'[  ] Python 3.11, pip và môi trường .venv chạy được.',
'[  ] Chuẩn bị danh sách câu hỏi và các lỗi cài đặt còn gặp.'
]:
    p(text)
h('4.5 Lỗi thường gặp', 2)
table(['Hiện tượng', 'Cách kiểm tra hoặc xử lý'], [
('Không nhận git hoặc flutter', 'Mở lại terminal sau khi cài hoặc sửa PATH. Kiểm tra đường dẫn Git và thư mục flutter\\bin; tránh giải nén thành flutter\\flutter ngoài ý muốn.'),
('flutter doctor báo lỗi Android', 'Đọc đúng mục lỗi. Kiểm tra SDK Manager, Command-line Tools, chạy lại lệnh cấp phép và kiểm tra thiết bị theo [4].'),
('Không thấy điện thoại', 'Kiểm tra cáp truyền dữ liệu, USB debugging và thông báo cấp quyền trên điện thoại; xem driver USB của hãng theo [4].'),
('py install không chạy', 'Có thể đang gọi Python Launcher cũ. Sau khi cài Install Manager, thử pymanager install 3.11; xem hướng dẫn xử lý xung đột tại [6].'),
('Activate.ps1 bị chặn', 'Dùng trực tiếp .\\.venv\\Scripts\\python.exe như phần 4.3 để kiểm tra và cài thư viện [7].'),
('pip báo không có bản phù hợp', 'Kiểm tra phiên bản Python, kiến trúc x64 và file requirements.txt. Với cấu hình CrySense này, dùng Python 3.11 x64 rồi gửi trainer thông báo lỗi nếu vẫn còn.')
], [4.7,12.7], 10)
h('Nguồn hướng dẫn cài đặt', 2)
p('Các liên kết dưới đây dẫn đến tài liệu chính thức; giao diện bộ cài có thể thay đổi theo phiên bản. Đối chiếu hướng dẫn ngày 30 tháng 10 năm 2026.').runs[0].font.size = Pt(10)
for label, url in [
('[1] Git for Windows và bộ cài', 'https://git-scm.com/install/windows'),
('[2] Git cấu hình lần đầu', 'https://git-scm.com/book/en/v2/Getting-Started-First-Time-Git-Setup'),
('[3] Flutter cài SDK và thiết lập PATH', 'https://docs.flutter.dev/install/manual'),
('[4] Flutter thiết lập môi trường Android', 'https://docs.flutter.dev/platform-integration/android/setup'),
('[5] Flutter tạo ứng dụng mới', 'https://docs.flutter.dev/reference/create-new-app'),
('[6] Python cài đặt và sử dụng trên Windows', 'https://docs.python.org/3/using/windows.html'),
('[7] Python tạo môi trường ảo với venv', 'https://docs.python.org/3/library/venv.html'),
('[8] TensorFlow 2.18.1 các gói cài đặt', 'https://pypi.org/project/tensorflow/2.18.1/'),
]:
    link(label, url)

# Page number footer for navigation in this handout.
footer = sec.footer.paragraphs[0]
footer.alignment = WD_ALIGN_PARAGRAPH.RIGHT
run = footer.add_run('CrySense  |  ')
run.font.name = 'Arial'; run.font.size = Pt(9)
field = OxmlElement('w:fldSimple'); field.set(qn('w:instr'), 'PAGE')
footer._p.append(field)
doc.core_properties.title = 'Buổi 1 Tổng quan dự án CrySense và chuẩn bị công cụ'
doc.core_properties.subject = 'Tài liệu tự học cho học viên'
doc.core_properties.author = 'CrySense'
doc.core_properties.keywords = 'CrySense, Git, Flutter, Python, Buổi 1'
doc.save(OUT)
print(OUT)
