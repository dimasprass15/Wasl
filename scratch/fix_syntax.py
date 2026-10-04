import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\widgets\talaqqi_call_controls.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

content = content.replace("import '../../../core/constants/app_colors.dart';", "import 'package:wasl/core/constants/app_colors.dart';")
content = content.replace("import '../screens/halaqoh_talaqqi_screen.dart' show TalaqqiCanvasMode;", "import 'package:wasl/features/talaqqi/models/annotation_model.dart' show TalaqqiCanvasMode;")

if not content.strip().endswith('}'):
    content += '\n}\n'

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
