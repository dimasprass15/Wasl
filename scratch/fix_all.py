import re

with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'r', encoding='utf-8') as f:
    content = f.read()

# Fix PipHelper
content = re.sub(r'\s*PipHelper\.[a-zA-Z0-9_]+\(.*?\);?', '', content)
content = content.replace("PipHelper.isPipModeSupported", "false")

def remove_method(text, start_str):
    idx = text.find(start_str)
    if idx == -1: return text
    brace_count = 0
    in_method = False
    end_idx = -1
    for i in range(idx, len(text)):
        if text[i] == '{':
            brace_count += 1
            in_method = True
        elif text[i] == '}':
            brace_count -= 1
        if in_method and brace_count == 0:
            end_idx = i + 1
            break
    if end_idx != -1:
        return text[:idx] + text[end_idx:]
    return text

# The botched network banner definition starts with `Widget TalaqqiNetworkBanner(`
botched_start = "Widget TalaqqiNetworkBanner("
idx = content.find(botched_start)
if idx != -1:
    brace_count = 0
    in_method = False
    end_idx = -1
    for i in range(idx, len(content)):
        if content[i] == '{':
            brace_count += 1
            in_method = True
        elif content[i] == '}':
            brace_count -= 1
        if in_method and brace_count == 0:
            end_idx = i + 1
            break
    if end_idx != -1:
        content = content[:idx] + content[end_idx:]

content = remove_method(content, 'Widget _buildCallControls(BuildContext context) {')
content = remove_method(content, 'Widget _buildTopHeader(BuildContext context) {')

with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'w', encoding='utf-8') as f:
    f.write(content)
print('Fixed all!')
