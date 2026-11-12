from pathlib import Path
import json, re
from pypdf import PdfReader
import pypdfium2 as pdfium
from docx import Document
from docx.oxml.ns import qn

work=Path(__file__).resolve().parent
pdf=work/'render/report.pdf'
reader=PdfReader(pdf)
engine=pdfium.PdfDocument(str(pdf))
pages=[]
for n,page in enumerate(reader.pages):
    text=page.extract_text()
    (work/'render'/f'page-{n+1:02}.txt').write_text(text,encoding='utf-8')
    engine[n].render(scale=1.8).to_pil().save(work/'render'/f'page-{n+1:02}.png')
    pages.append({'page':n+1,'characters':len(text),'opening':text[:115].replace('\n',' '),'end':text[-100:].replace('\n',' ')})
document=Document(work.parent/'CrySense_Bao_cao_Phu_luc_3_1tr5.docx')
s=document.sections[0]
report={'pdf_pages':len(reader.pages),'page_details':pages,'tables':len(document.tables),'figures':len(document.inline_shapes),
        'body_font':document.styles['Normal'].font.name,'body_size_pt':document.styles['Normal'].font.size.pt,
        'margins_cm':{a:round(getattr(s,a).cm,3) for a in ['top_margin','bottom_margin','left_margin','right_margin']},
        'author':document.core_properties.author,'last_modified_by':document.core_properties.last_modified_by}
assert len(reader.pages)==15, f'Expected 15 pages, got {len(reader.pages)}'
assert len(document.tables)==7 and len(document.inline_shapes)==7
assert document.core_properties.author=='' and document.core_properties.last_modified_by==''
assert document.styles['Normal'].font.size.pt==13
scenario=json.loads((work/'illustrative_scenario.json').read_text(encoding='utf-8'))
assert sum(map(sum,scenario['detector_matrix']))==750
assert sum(map(sum,scenario['class_matrix']))==600
assert abs(scenario['detector_metrics']['accuracy']-.94)<1e-12
assert abs(scenario['class_metrics']['accuracy']-.86)<1e-12
budget=json.loads((work/'price_sources.json').read_text(encoding='utf-8'))
assert budget['quoted_subtotal_vnd']+budget['allowance_vnd']+budget['contingency_and_delivery_vnd']==1500000
assert all('[Cần bổ sung' not in cell.text for row in document.tables[5].rows for cell in row.cells)
report['budget_vnd']=budget['budget_vnd']
report['illustrative_detector_metrics']=scenario['detector_metrics']
report['illustrative_class_metrics']=scenario['class_metrics']
(work/'qa.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps(report,ensure_ascii=True,indent=2))
