import re

with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'r', encoding='utf-8') as f:
    content = f.read()

start_idx = content.find(") {\n    final isCompactLandscape = MediaQuery.of(context)")
if start_idx != -1:
    brace_count = 0
    in_method = False
    end_idx = -1
    for i in range(start_idx, len(content)):
        if content[i] == '{':
            brace_count += 1
            in_method = True
        elif content[i] == '}':
            brace_count -= 1
        if in_method and brace_count == 0:
            end_idx = i + 1
            break
    
    if end_idx != -1:
        content = content[:start_idx] + content[end_idx:]

content = content.replace("import '../../../core/utils/pip_helper.dart';", "")
content = re.sub(r'\s*await PipHelper\.enterPipMode\(\);', '', content)
content = re.sub(r'\s*await PipHelper\.exitPipMode\(\);', '', content)
content = re.sub(r'\s*PipHelper\.[a-zA-Z0-9_]+\(.*?\);?', '', content)
content = content.replace("isTemporaryAway: _isTemporaryAway", "")
content = content.replace(", isTemporaryAway: _isTemporaryAway", "")
content = content.replace("import '../../teacher/widgets/share_class_modal.dart';", "")

with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'w', encoding='utf-8') as f:
    f.write(content)
print('Patched!')
