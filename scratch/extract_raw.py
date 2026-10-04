"""
Extract _buildTopHeader, _buildCallControls, _buildUniformControlButton
from halaqoh_talaqqi_screen.dart and write them as standalone widgets.
"""

import re

SCREEN = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'

with open(SCREEN, 'r', encoding='utf-8') as f:
    content = f.read()
    lines_list = content.splitlines()

def extract_method(content, start_str):
    idx = content.find(start_str)
    if idx == -1:
        return None, -1, -1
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
    return content[idx:end_idx], idx, end_idx

# ========================
# 1. EXTRACT _buildCallControls + _buildUniformControlButton
# ========================
ctrl_code, ctrl_start, ctrl_end = extract_method(content, 'Widget _buildCallControls(BuildContext context) {')
btn_code, btn_start, btn_end = extract_method(content, 'Widget _buildUniformControlButton({')

print(f"CallControls: {len(ctrl_code.splitlines())} lines")
print(f"UniformButton: {len(btn_code.splitlines())} lines")

with open(r'd:\Tahseena\wasl\scratch\ctrl_raw.dart', 'w', encoding='utf-8') as f:
    f.write(ctrl_code)
with open(r'd:\Tahseena\wasl\scratch\btn_raw.dart', 'w', encoding='utf-8') as f:
    f.write(btn_code)

# ========================
# 2. EXTRACT _buildTopHeader
# ========================
hdr_code, hdr_start, hdr_end = extract_method(content, 'Widget _buildTopHeader(BuildContext context) {')
print(f"TopHeader: {len(hdr_code.splitlines())} lines")

with open(r'd:\Tahseena\wasl\scratch\hdr_raw.dart', 'w', encoding='utf-8') as f:
    f.write(hdr_code)

print("Done extracting raw code.")
