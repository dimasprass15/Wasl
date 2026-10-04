import re
file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\widgets\talaqqi_call_controls.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

content = content.replace("import 'package:wasl/core/constants/app_colors.dart';", "import 'package:wasl/core/theme/app_colors.dart';")

if not content.strip().endswith('}'):
    content += '\n}\n'

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
