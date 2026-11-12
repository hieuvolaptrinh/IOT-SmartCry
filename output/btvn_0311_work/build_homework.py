from pathlib import Path
from docx import Document
from docx.shared import Cm, Pt, RGBColor
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.enum.table import WD_TABLE_ALIGNMENT, WD_CELL_VERTICAL_ALIGNMENT
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.opc.constants import RELATIONSHIP_TYPE as RT

ROOT = Path(__file__).resolve().parent
OUT = ROOT.parent / 'Bai_tap_ve_nha_Android_Studio_va_Website_ca_nhan_03112026.docx'
doc = Document()
for border in list(doc.styles.element.iter(qn('w:pBdr'))):
    border.getparent().remove(border)
sec = doc.sections[0]
sec.page_width, sec.page_height = Cm(21), Cm(29.7)
sec.top_margin, sec.bottom_margin = Cm(1.65), Cm(1.65)
sec.left_margin, sec.right_margin = Cm(1.9), Cm(1.9)
sec.footer_distance = Cm(.8)

for name in ['Normal', 'Title', 'Subtitle', 'Heading 1', 'Heading 2', 'Heading 3']:
    s = doc.styles[name]
    s.font.name = 'Arial'
    s.font.color.rgb = RGBColor(0, 0, 0)
    s.element.get_or_add_rPr().rFonts.set(qn('w:eastAsia'), 'Arial')
normal = doc.styles['Normal']
normal.font.size = Pt(10.5)
normal.paragraph_format.line_spacing = 1.1
normal.paragraph_format.space_after = Pt(5)
for name, size, before, after in [('Title', 23, 0, 10), ('Heading 1', 17, 0, 9), ('Heading 2', 12, 9, 5)]:
    s = doc.styles[name]
    s.font.size = Pt(size)
    s.font.bold = True
    s.paragraph_format.space_before = Pt(before)
    s.paragraph_format.space_after = Pt(after)
    s.paragraph_format.keep_with_next = True

def p(text='', bold=False, size=None):
    para = doc.add_paragraph()
    r = para.add_run(text)
    r.bold = bold
    if size:
        r.font.size = Pt(size)
    return para

def h(text, level=1):
    return doc.add_paragraph(text, style=f'Heading {level}')

def step(n, title, body):
    para = doc.add_paragraph()
    para.add_run(f'{n}. {title} ').bold = True
    para.add_run(body)
    return para

def bullet(text):
    para = p('• ' + text)
    para.paragraph_format.left_indent = Cm(.15)
    para.paragraph_format.first_line_indent = Cm(-.15)
    return para

def link(label, url, size=9):
    para = doc.add_paragraph()
    para.paragraph_format.space_after = Pt(4)
    r = para.add_run(label + ' ')
    r.font.size = Pt(size)
    rel = para.part.relate_to(url, RT.HYPERLINK, is_external=True)
    el = OxmlElement('w:hyperlink')
    el.set(qn('r:id'), rel)
    run = OxmlElement('w:r')
    props = OxmlElement('w:rPr')
    color = OxmlElement('w:color'); color.set(qn('w:val'), '175A8C'); props.append(color)
    sz = OxmlElement('w:sz'); sz.set(qn('w:val'), str(int(size*2))); props.append(sz)
    under = OxmlElement('w:u'); under.set(qn('w:val'), 'single'); props.append(under)
    run.append(props)
    t = OxmlElement('w:t'); t.text = url; run.append(t)
    el.append(run); para._p.append(el)
    return para

def code(text, size=9):
    para = doc.add_paragraph()
    para.paragraph_format.left_indent = Cm(.35)
    para.paragraph_format.space_before = Pt(2)
    para.paragraph_format.space_after = Pt(7)
    para.paragraph_format.line_spacing = 1.02
    r = para.add_run(text)
    r.font.name = 'Consolas'; r.font.size = Pt(size)
    return para

def page():
    doc.add_page_break()

def table(headers, rows, widths):
    t = doc.add_table(rows=1, cols=len(headers))
    t.alignment = WD_TABLE_ALIGNMENT.CENTER
    t.autofit = False
    for col, width in zip(t.columns, widths):
        col.width = Cm(width)
    for i, val in enumerate(headers):
        t.rows[0].cells[i].text = val
    header = OxmlElement('w:tblHeader'); t.rows[0]._tr.get_or_add_trPr().append(header)
    for row in rows:
        cells = t.add_row().cells
        for i, val in enumerate(row):
            cells[i].text = val
    for ri, row in enumerate(t.rows):
        keep = OxmlElement('w:cantSplit'); row._tr.get_or_add_trPr().append(keep)
        for ci, cell in enumerate(row.cells):
            cell.width = Cm(widths[ci])
            cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
            tcPr = cell._tc.get_or_add_tcPr()
            shade = OxmlElement('w:shd')
            shade.set(qn('w:fill'), 'E7EFF7' if ri == 0 else ('F6F8FA' if ri % 2 == 0 else 'FFFFFF'))
            tcPr.append(shade)
            margins = OxmlElement('w:tcMar')
            for side in ['top', 'left', 'bottom', 'right']:
                el = OxmlElement('w:' + side); el.set(qn('w:w'), '95'); el.set(qn('w:type'), 'dxa'); margins.append(el)
            tcPr.append(margins)
            borders = OxmlElement('w:tcBorders')
            for side in ['top', 'left', 'bottom', 'right']:
                el = OxmlElement('w:' + side); el.set(qn('w:val'), 'single'); el.set(qn('w:sz'), '4'); el.set(qn('w:color'), 'D9D9D9'); borders.append(el)
            tcPr.append(borders)
            for para in cell.paragraphs:
                para.paragraph_format.space_after = Pt(0)
                para.paragraph_format.line_spacing = 1.02
                for r in para.runs:
                    r.font.size = Pt(9)
                    r.bold = ri == 0
    p('').paragraph_format.space_after = Pt(0)

# Page 1
doc.add_paragraph('Bài tập về nhà', style='Title')
p('Cài đặt Android Studio và tạo website cá nhân', bold=True, size=14)
p('Hạn nộp 03/11/2026  |  Nộp trên Drive chung của lớp', bold=True, size=11)
p('Các em hoàn thành hai nhiệm vụ dưới đây để chuẩn bị môi trường học Android và luyện cách đưa một website lên Internet. Làm theo từng bước, kiểm tra kết quả và lưu minh chứng ngay trong quá trình thực hiện.')
table(['Bài tập', 'Kết quả cần có'], [
    ('1  Android Studio', 'Cài Android Studio và SDK; tạo dự án mẫu, chạy thử trên điện thoại Android hoặc máy ảo.'),
    ('2  Website cá nhân', 'Tự tạo trang index.html giới thiệu bản thân; đăng mã nguồn lên GitHub và triển khai bằng GitHub Pages.')
], [4.0, 13.2])
p('Lời nhắn của anh', bold=True)
p('Anh đã giao cho em hai nhiệm vụ này. Nhiệm vụ của em là tự cài đặt và tự nghiên cứu. Em có thể xem video, đọc tài liệu và thử lại từng bước. Nếu chưa hiểu chỗ nào thì nhắn anh, kèm ảnh lỗi và mô tả em đang làm đến bước nào.')
h('Yêu cầu máy tính cho Android Studio', 2)
p('Bảng dưới áp dụng cho Windows x64 theo yêu cầu của Android Developers [1]. Studio là phần mềm lập trình; Emulator là máy ảo Android.', size=10)
table(['Thành phần', 'Tối thiểu', 'Khuyến nghị'], [
    ('Hệ điều hành', 'Windows 10 64 bit; Windows ARM chưa được hỗ trợ', 'Windows 64 bit bản mới'),
    ('RAM', 'Studio 8 GB; kèm Emulator 16 GB', '32 GB'),
    ('CPU', 'Core i5 thế hệ 8 hoặc AMD Zen Ryzen tương đương; hỗ trợ VT-x hoặc AMD-V', 'CPU đời mới, hỗ trợ ảo hóa'),
    ('Dung lượng trống', 'Studio 8 GB; kèm Emulator 16 GB', 'SSD còn ít nhất 32 GB'),
    ('Màn hình', '1280 × 800', '1920 × 1080'),
    ('GPU', 'Studio không yêu cầu riêng; kèm Emulator cần GPU 4 GB VRAM theo bảng chính thức', 'Kèm Emulator 8 GB VRAM')
], [3.05, 8.25, 5.9])
p('Cách kiểm tra: Settings > System > About để xem CPU, RAM và System type; This PC để xem ổ trống; Ctrl + Shift + Esc > Performance > CPU để xem Virtualization. Nếu máy yếu, ưu tiên điện thoại thật và báo anh khi cấu hình chưa đáp ứng.', size=10)
link('[1] Yêu cầu hệ thống hiện hành', 'https://developer.android.com/studio/install')

# Page 2
page()
h('Bài 1 Cài đặt Android Studio')
p('Chuẩn bị mạng ổn định, cắm sạc và để đủ dung lượng cho SDK, dự án và các lần cập nhật. Hướng dẫn chính dùng Windows; các em dùng Mac xem ghi chú cuối trang.')
link('Video mẫu anh gửi', 'https://www.youtube.com/watch?v=9crvBIhUess', 10)
p('Ghi chú: video dùng để tham khảo thao tác. Tên phiên bản và vị trí nút có thể khác; tải bộ cài từ trang chính thức và đối chiếu tài liệu khi cần.', size=10)
h('Tải và cài phần mềm', 2)
step(1, 'Mở trang tải chính thức.', 'Truy cập https://developer.android.com/studio. Chọn bản ổn định dành cho Windows, đọc điều khoản và tải file cài .exe. Tránh chọn bản thử nghiệm nếu chưa có yêu cầu.')
step(2, 'Chạy bộ cài.', 'Mở file .exe vừa tải. Khi Windows hỏi quyền cài đặt, kiểm tra đúng bộ cài Android Studio rồi đồng ý. Chọn Next và giữ thành phần Android Studio; thêm Android Virtual Device nếu có tùy chọn và em định dùng máy ảo.')
step(3, 'Hoàn tất cài đặt.', 'Giữ đường dẫn mặc định nếu chưa có lý do thay đổi, chọn Install, chờ hoàn tất rồi Finish và mở Android Studio.')
step(4, 'Thiết lập lần đầu.', 'Nếu cài mới và được hỏi nhập cấu hình cũ, chọn Do not import settings. Trong Setup Wizard chọn Standard nếu có, chọn giao diện phù hợp và bấm Next.')
step(5, 'Tải thành phần cần thiết.', 'Xem danh sách SDK, đọc và chấp nhận giấy phép phù hợp rồi chọn Finish. Giữ kết nối mạng đến khi tải xong; màn hình Welcome xuất hiện là đã mở được phần mềm.')
link('Hướng dẫn thao tác cài đặt', 'https://developer.android.com/codelabs/basic-android-kotlin-compose-install-android-studio')
h('Kiểm tra Android SDK', 2)
step(6, 'Mở SDK Manager.', 'Ở màn hình Welcome, tìm More Actions > SDK Manager; khi đã mở dự án, dùng Tools > SDK Manager.')
step(7, 'Kiểm tra hai thẻ.', 'Trong SDK Platforms, cài một Android SDK Platform ổn định theo dự án. Trong SDK Tools, kiểm tra Android SDK Build-Tools và Android SDK Platform-Tools; thêm Android Emulator nếu dùng máy ảo. Chọn Apply hoặc OK để tải các mục thiếu.')
p('Android SDK là bộ công cụ để biên dịch và chạy ứng dụng. Ghi lại Android SDK Location; không cần tải tất cả phiên bản Android. Bài này chưa yêu cầu cài Flutter, NDK hay CMake.', size=10)
link('Tài liệu SDK Manager', 'https://developer.android.com/studio/intro/update#sdk-manager')
h('Nếu em dùng macOS hoặc Linux', 2)
p('Mac: chọn đúng bản Apple Silicon hoặc Intel, mở .dmg, kéo Android Studio vào Applications rồi chạy Setup Wizard. Mac tối thiểu macOS 12; RAM 8 GB cho Studio, 16 GB kèm Emulator. Linux: cần bản 64 bit tương thích và glibc 2.31 trở lên; tải .tar.gz, giải nén và chạy launcher trong android-studio/bin. Xem đầy đủ yêu cầu cho hệ điều hành tại [1].', size=10)

# Page 3
page()
h('Bài 1 Kiểm tra cài đặt và chạy thử')
h('Tạo dự án mẫu', 2)
step(8, 'Tạo dự án.', 'Tại Welcome chọn New Project > Phone and Tablet > Empty Activity > Next. Đặt tên BaiTapAndroid_HoTenKhongDau, chọn thư mục dễ tìm và giữ Kotlin cùng cấu hình mặc định của mẫu. Với Minimum SDK, chọn mức mà thiết bị thử nghiệm đáp ứng.')
step(9, 'Chờ dự án sẵn sàng.', 'Chọn Finish, đợi Gradle Sync và tải thư viện hoàn tất. Lần đầu có thể lâu tùy máy và mạng. Nếu IDE báo lỗi, đọc thông báo trước khi thay đổi cấu hình.')
link('Tạo dự án Android', 'https://developer.android.com/studio/projects/create-project')
h('Chọn một trong hai cách chạy', 2)
p('Cách A Dùng điện thoại Android thật', bold=True)
step(10, 'Bật chế độ nhà phát triển.', 'Trên điện thoại vào Settings > About phone, tìm Build number và chạm 7 lần để mở Developer options; một số hãng đặt mục này trong Software information. Vào Developer options và bật USB debugging.')
step(11, 'Kết nối và chạy.', 'Dùng cáp có truyền dữ liệu nối điện thoại với máy tính, mở khóa và đồng ý thông báo cho phép USB debugging trên điện thoại của em. Nếu Windows chưa nhận, cài driver USB của hãng. Trong Android Studio chọn điện thoại ở danh sách thiết bị và bấm Run hình tam giác.')
link('Hướng dẫn dùng thiết bị thật', 'https://developer.android.com/studio/run/device')
p('Cách B Dùng máy ảo Android', bold=True)
step(10, 'Tạo thiết bị ảo.', 'Mở Tools > Device Manager > Create Device hoặc nút dấu cộng. Chọn một mẫu điện thoại, Next; tải system image phù hợp kiến trúc máy, có API không thấp hơn Minimum SDK của dự án. Chọn Finish.')
step(11, 'Khởi động và chạy.', 'Nhấn nút chạy cạnh máy ảo, chờ màn hình Android mở. Chọn máy ảo trong thanh thiết bị của dự án và bấm Run. Nếu có lỗi ảo hóa, kiểm tra Intel VT-x hoặc AMD-V; trên Windows đối chiếu hướng dẫn Windows Hypervisor Platform trong tài liệu bên dưới rồi khởi động lại khi được yêu cầu.')
link('Tạo máy ảo', 'https://developer.android.com/studio/run/managing-avds')
link('Thiết lập tăng tốc máy ảo', 'https://developer.android.com/studio/run/emulator-acceleration')
h('Kết quả và minh chứng của bài 1', 2)
p('Đạt khi Android Studio mở được, SDK đã cài, dự án đồng bộ thành công và ứng dụng mẫu hiện trên điện thoại hoặc máy ảo. Chưa cần tự viết một ứng dụng hoàn chỉnh.')
bullet('Lưu 01_cau_hinh_may.png và 02_android_studio.png để thể hiện cấu hình máy và dự án đã mở.')
bullet('Lưu 03_sdk.png và 04_chay_thu.png để thể hiện SDK đã cài và ứng dụng mẫu đang chạy. Có thể chụp điện thoại thật.')
p('Nếu còn lỗi: ghi đúng bước, chụp đầy đủ thông báo và nhắn anh. Chưa chạy được thì ghi rõ trạng thái, không dùng ảnh minh chứng của người khác.', size=10)

# Page 4
page()
h('Bài 2 Tạo website cá nhân')
p('Em tự làm một trang giới thiệu bản thân bằng HTML và CSS, sau đó triển khai lên GitHub Pages để người khác mở được bằng đường link. Bài này dùng website tĩnh, không yêu cầu máy chủ hay cơ sở dữ liệu.')
h('Nội dung cần có', 2)
bullet('Họ tên, lớp hoặc nhóm học; một đoạn giới thiệu ngắn do em tự viết.')
bullet('Sở thích, kỹ năng đang học và mục tiêu học tập của em.')
bullet('Ít nhất một hình ảnh phù hợp hoặc ảnh đại diện; một liên kết hoạt động, ví dụ tới tài khoản GitHub.')
bullet('Có màu sắc, cỡ chữ và khoảng cách dễ đọc; mở được trên máy tính và màn hình điện thoại.')
p('Website được công khai trên Internet. Chỉ đưa thông tin em muốn chia sẻ; tránh đăng địa chỉ nhà, số điện thoại, giấy tờ, mật khẩu hoặc thông tin riêng tư.', size=10)
h('Làm lần lượt trên máy tính', 2)
step(1, 'Tạo thư mục làm bài.', 'Tạo website-ca-nhan ở vị trí dễ tìm. Dùng VS Code hoặc trình soạn thảo văn bản em đã có; tạo file index.html bên trong thư mục này. Nếu dùng Notepad, khi Save As chọn All Files để tránh lưu thành index.html.txt.')
step(2, 'Tạo nội dung.', 'Viết cấu trúc HTML với <!DOCTYPE html>, <html lang="vi">, <head> và <body>. Trong <head> thêm <meta charset="UTF-8">, <meta name="viewport" content="width=device-width, initial-scale=1.0"> và <title>. Trong <body> dùng tiêu đề, đoạn văn, danh sách, hình ảnh và liên kết để thể hiện các nội dung được giao.')
step(3, 'Tự định dạng.', 'Có thể viết CSS trong thẻ <style> của index.html cho đơn giản, hoặc tạo style.css rồi liên kết đúng. Tự chọn bố cục; không chỉ thay tên vào trang của bạn khác.')
step(4, 'Chuẩn bị ảnh và đường dẫn.', 'Đặt ảnh trong thư mục images, ví dụ images/avatar.jpg. Dùng đường dẫn tương đối như images/avatar.jpg hoặc ./style.css; kiểm tra đúng tên và phần mở rộng. Không dùng đường dẫn ổ đĩa trên máy như C:\\Users\\...')
step(5, 'Mở thử.', 'Lưu file bằng UTF-8 rồi mở index.html trong trình duyệt. Mỗi lần sửa, lưu và tải lại trang. Kiểm tra tiếng Việt, ảnh, liên kết; thu nhỏ cửa sổ để xem bố cục trên màn hình hẹp.')
h('Chú thích trong file HTML', 2)
p('Ở đầu file index.html, thêm chú thích dưới đây và thay phần họ tên, lớp bằng thông tin của em. Chú thích không hiện trên giao diện website.')
code('<!--\nHọ tên: Nguyễn Văn An | Lớp: ...\nBài tập anh giao: tạo website cá nhân và deploy lên GitHub Pages.\nEm tự cài đặt, tự nghiên cứu; chưa hiểu chỗ nào thì nhắn anh.\n-->')
p('Giữ tên file chính là index.html để GitHub Pages mở trang chủ đúng cách. Họ tên của em sẽ được ghi trong thư mục nộp bài và chú thích, không cần đổi index.html thành tên em.', bold=True, size=10)

# Page 5
page()
h('Bài 2 Đưa website lên GitHub Pages')
p('Các bước dưới dùng trình duyệt để tải file trực tiếp lên GitHub. Em chưa cần dùng dòng lệnh Git để hoàn thành bài này.')
link('Có thể tra YouTube theo video anh gửi', 'https://www.youtube.com/watch?v=ogkbC0uxWTE', 10)
p('Ghi chú: có thể xem video trên để tự nghiên cứu cách deploy. Nếu giao diện khác, tìm các mục Settings, Pages, Source và Branch theo hướng dẫn bên dưới.', size=10)
h('Tạo kho mã nguồn và tải bài lên', 2)
step(6, 'Tạo hoặc đăng nhập tài khoản.', 'Mở https://github.com, đăng ký nếu chưa có, xác minh email rồi đăng nhập. Ghi nhớ username của em, ví dụ nguyenan123; username khác với họ tên hiển thị.')
step(7, 'Tạo repository.', 'Chọn dấu cộng > New repository. Đặt tên website-ca-nhan, chọn Public, bật Add README rồi chọn Create repository. Repository là nơi lưu mã nguồn; với GitHub Free, bài này dùng kho công khai.')
step(8, 'Tải mã nguồn.', 'Trong thẻ Code chọn Add file > Upload files. Kéo index.html, style.css nếu có và thư mục images vào vùng tải; giữ nguyên cấu trúc. Viết nội dung commit như “Them website ca nhan”, chọn nhánh main nếu được hỏi rồi Commit changes.')
p('Kiểm tra lại thẻ Code: phải nhìn thấy index.html ngay ở cấp ngoài cùng, cùng cấp với README.md. Nếu chỉ thấy một thư mục website-ca-nhan chứa index.html, em đã tải thừa một lớp thư mục; đưa các file ra cấp ngoài cùng trước khi bật Pages.', size=10)
link('Hướng dẫn tải file lên repository', 'https://docs.github.com/en/repositories/working-with-files/managing-files/adding-a-file-to-a-repository')
h('Bật GitHub Pages', 2)
step(9, 'Chọn nguồn triển khai.', 'Mở repository > Settings > Pages. Trong Build and deployment, tại Source chọn Deploy from a branch. Tại Branch chọn main, thư mục /(root), sau đó Save.')
step(10, 'Chờ xuất bản.', 'Mở thẻ Actions để xem tiến trình triển khai. Khi hoàn tất thành công, quay lại Settings > Pages và chọn Visit site hoặc sao chép đường link được hiển thị. Việc xuất bản có thể mất khoảng 10 phút.')
step(11, 'Mở đúng đường link.', 'Với repository website-ca-nhan, địa chỉ thường có dạng https://USERNAME.github.io/website-ca-nhan/. Thay USERNAME bằng username thật. Ví dụ username nguyenan123 thì mở https://nguyenan123.github.io/website-ca-nhan/.')
step(12, 'Kiểm tra và cập nhật.', 'Mở link trong cửa sổ ẩn danh hoặc điện thoại; kiểm tra ảnh, chữ và liên kết. Khi sửa bài, tải lại các file đã sửa vào đúng vị trí, Commit changes rồi đợi Pages triển khai lại.')
link('Tài liệu chọn nhánh và thư mục triển khai', 'https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site')
p('Phân biệt hai link: repository là https://github.com/USERNAME/website-ca-nhan; website đã deploy là https://USERNAME.github.io/website-ca-nhan/. Em cần nộp cả hai link.', bold=True, size=10)

# Page 6
page()
h('Tự kiểm tra và xử lý lỗi')
h('Khi cài Android Studio', 2)
p('Tải SDK hoặc Gradle mãi chưa xong: kiểm tra Internet, dung lượng trống và thông báo trong cửa sổ tiến trình. Nếu báo thiếu một SDK Platform, mở SDK Manager và cài đúng bản dự án yêu cầu; đừng cài toàn bộ danh sách.')
p('Máy ảo không khởi động hoặc quá chậm: kiểm tra RAM, GPU và ảo hóa; đóng bớt phần mềm, chỉ chạy một máy ảo. Nếu máy không đáp ứng yêu cầu, thử dùng điện thoại Android thật theo Cách A và báo anh tình trạng máy.')
p('Không thấy điện thoại: đổi cáp truyền dữ liệu hoặc cổng USB, mở khóa máy, kiểm tra USB debugging và xác nhận cấp quyền. Trên Windows, kiểm tra driver của đúng hãng điện thoại.')
h('Khi deploy website', 2)
p('Trang báo 404: lấy lại link từ Settings > Pages, kiểm tra index.html viết thường, nằm đúng cấp ngoài cùng; nguồn triển khai phải là main và /(root). Kiểm tra Actions xem đã triển khai thành công chưa.')
p('Ảnh mất hoặc CSS không chạy: kiểm tra đã tải đủ file chưa, đường dẫn có đúng thư mục và chữ hoa chữ thường không. Ví dụ avatar.jpg khác Avatar.jpg. Với bài này nên dùng images/avatar.jpg và ./style.css thay vì đường dẫn bắt đầu bằng dấu /.')
p('Website vẫn hiện bản cũ: xác nhận lần sửa đã Commit changes, đợi triển khai hoàn tất rồi tải lại trang hoặc mở cửa sổ ẩn danh. Chụp minh chứng sau khi phiên bản mới hiển thị.')
link('Tra cứu lỗi 404', 'https://docs.github.com/en/pages/getting-started-with-github-pages/troubleshooting-404-errors-for-github-pages-sites')
h('Danh sách kiểm tra trước khi nộp', 2)
for s in [
    'Em đã kiểm tra cấu hình máy, cài Android Studio và SDK.',
    'Em đã tạo dự án mẫu và chạy trên điện thoại hoặc máy ảo; nếu lỗi, đã ghi rõ và nhắn anh.',
    'Trang cá nhân có nội dung do em tự viết, CSS dễ đọc, ảnh và liên kết hoạt động.',
    'File chính tên index.html, có chú thích ghi họ tên, lớp và nhiệm vụ.',
    'Repository có đủ HTML, CSS và ảnh; GitHub Pages mở được trên Internet.',
    'Em đã lưu link website, link repository và ảnh minh chứng.',
    'Thư mục nộp có đúng tên, đủ file và đã kiểm tra lại trên Drive chung.'
]:
    p('[  ] ' + s)
h('Khi cần anh hỗ trợ', 2)
p('Nhắn theo mẫu: “Em tên …, lớp …, đang làm bài …, bước …; em đã thử … nhưng gặp lỗi …”. Gửi ảnh rõ thông báo, cấu hình máy nếu liên quan, link repository hoặc website nếu đang lỗi deploy. Em vẫn tiếp tục phần còn làm được trong lúc chờ hỗ trợ.')

# Page 7
page()
h('Nộp bài trên Drive chung')
p('Hạn nộp 03/11/2026', bold=True, size=14)
p('Nộp vào Drive chung do anh gửi trong nhóm lớp. Mỗi em tạo một thư mục riêng, đặt đúng họ tên và lớp để anh nhận diện bài; không sửa hoặc xóa bài của bạn khác.')
h('Đặt tên và sắp xếp file', 2)
p('Tên thư mục: Lop_HoTenKhongDau_BTVN_0311. Ví dụ: 10A1_NguyenVanAn_BTVN_0311. Thay bằng lớp và họ tên thật của em; giữ file website là index.html.')
code('10A1_NguyenVanAn_BTVN_0311/\n  01_AndroidStudio/\n    01_cau_hinh_may.png\n    02_android_studio.png\n    03_sdk.png\n    04_chay_thu.png\n  02_Website/\n    index.html\n    style.css                 (nếu tách CSS riêng)\n    images/                   (ảnh website sử dụng)\n    05_website_online.png\n    06_github_pages.png\n  ThongTinNopBai.txt')
p('05_website_online.png cần thấy website và thanh địa chỉ. 06_github_pages.png chụp Settings > Pages thể hiện cấu hình triển khai. Bài 1 nộp ảnh minh chứng; không cần tải bộ cài, SDK, máy ảo hay toàn bộ dự án Android lên Drive.', size=10)
h('Thông tin cần điền khi nộp bài', 2)
p('Tạo file ThongTinNopBai.txt bằng trình soạn thảo văn bản và điền đủ các mục sau:')
code('Họ tên: ...\nLớp hoặc nhóm: ...\nLink website GitHub Pages: https://...\nLink repository GitHub: https://github.com/...\nCấu hình máy: hệ điều hành ..., CPU ..., RAM ...\nBài 1: đã chạy trên ... / còn lỗi tại bước ...\nBài 2: đã deploy ... / còn lỗi ...\nĐiều em tự tìm hiểu được: ...\nCâu hỏi muốn nhờ anh hỗ trợ: ...')
h('Thao tác nộp', 2)
step(1, 'Mở Drive chung.', 'Đăng nhập tài khoản có quyền truy cập đường link anh đã gửi. Nếu chưa vào được hoặc chưa có link, nhắn anh để được hỗ trợ.')
step(2, 'Tải thư mục của em.', 'Trong thư mục lớp được chỉ định, chọn Mới > Tải thư mục lên (New > Folder upload) rồi chọn thư mục bài đã chuẩn bị. Đợi quá trình tải hoàn tất.')
step(3, 'Kiểm tra lần cuối.', 'Mở thư mục trên Drive, xác nhận đúng tên, đủ index.html, tài nguyên và minh chứng. Mở ThongTinNopBai.txt để kiểm tra hai link; thử mở link website một lần nữa.')
p('Anh đã giao nhiệm vụ; phần thực hành là của em. Chủ động tự cài đặt, tự nghiên cứu và nhắn anh khi chưa hiểu chỗ nào. Nhớ nộp đủ hai bài trước hạn nhé!', bold=True)

footer = sec.footer.paragraphs[0]
footer.alignment = WD_ALIGN_PARAGRAPH.RIGHT
r = footer.add_run('Bài tập về nhà  |  '); r.font.size = Pt(8); r.font.name = 'Arial'
field = OxmlElement('w:fldSimple'); field.set(qn('w:instr'), 'PAGE'); footer._p.append(field)
doc.core_properties.title = 'Bài tập về nhà cài đặt Android Studio và tạo website cá nhân'
doc.core_properties.subject = 'Hướng dẫn tự học và nộp bài trước hạn 03 tháng 11 năm 2026'
doc.core_properties.author = ''
doc.core_properties.keywords = 'Android Studio, GitHub Pages, bài tập về nhà, 03/11/2026'
doc.save(OUT)
print(OUT)
