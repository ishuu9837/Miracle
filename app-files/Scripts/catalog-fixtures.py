"""Additional generated, non-personal fixtures for the catalog probe."""
import sys, subprocess
from pathlib import Path
root=Path(sys.argv[1])
objects=[
'<< /Type /Catalog /Pages 2 0 R /Names << /EmbeddedFiles << /Names [(sample.txt) 4 0 R] >> >> >>',
'<< /Type /Pages /Count 1 /Kids [3 0 R] >>',
'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 300] /Resources << >> >>',
'<< /Type /Filespec /F (sample.txt) /EF << /F 5 0 R >> >>',
'<< /Type /EmbeddedFile /Length 7 >>\nstream\nMiracle\nendstream']
pdf='%PDF-1.7\n'
offsets=[]
for i,obj in enumerate(objects,1):
    offsets.append(len(pdf))
    pdf+=f'{i} 0 obj\n{obj}\nendobj\n'
start=len(pdf)
pdf+='xref\n0 6\n0000000000 65535 f \n'+''.join(f'{i:010d} 00000 n \n' for i in offsets)
pdf+=f'trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n'
(root/'attachment.pdf').write_text(pdf)
subprocess.run(['openssl','req','-x509','-newkey','rsa:2048','-nodes','-keyout','/dev/null','-out',root/'sample.pem','-subj','/CN=example.test','-days','1'],check=True)
subprocess.run(['say','-o',root/'speech.aiff','Welcome to Miracle. This is a short recording for testing subtitles.'],check=True)
subprocess.run(['sips','-s','format','png','/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/GenericApplicationIcon.icns','--out',root/'subject.png'],check=True)
