import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

content = content.replace("import '../../../core/utils/pip_helper.dart';", "")
content = re.sub(r'PipHelper\.[a-zA-Z]+\(.*?\);', '// Pip disabled', content)
content = content.replace('isTemporaryAway: true,', '// isTemporaryAway: true,')

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
