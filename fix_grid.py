import re

def extract_method(content, method_name):
    idx = content.find(method_name)
    if idx == -1: return None
    
    # find the start of the method signature
    start_idx = content.rfind('  Widget ', 0, idx)
    if start_idx == -1: start_idx = content.rfind('  void ', 0, idx)
    
    # find the opening brace
    brace_idx = content.find('{', idx)
    if brace_idx == -1: return None
    
    # count braces to find the end
    count = 0
    end_idx = -1
    for i in range(brace_idx, len(content)):
        if content[i] == '{': count += 1
        elif content[i] == '}':
            count -= 1
            if count == 0:
                end_idx = i + 1
                break
                
    if end_idx != -1:
        return content[start_idx:end_idx]
    return None

with open('temp_utf8.txt', 'r', encoding='utf-8') as f:
    full = f.read()

m1 = extract_method(full, '_buildSoloParticipantStage')
m2 = extract_method(full, '_buildParticipantCard')
m3 = extract_method(full, '_buildAvatarTile')
m4 = extract_method(full, '_buildNetworkQualityIndicator')

with open('lib/features/talaqqi/screens/private_talaqqi_video_grid.dart', 'r', encoding='utf-8') as f:
    grid = f.read()

# Replace the broken ones
import re
grid = re.sub(r'  Widget _buildSoloParticipantStage\([^)]+\)\s*(?:\{|\n)', m1 + '\n', grid, count=1)
# For the rest, the python refactor script left something like:
# Widget _buildParticipantCard({ ... } (missing body)
grid = re.sub(r'  Widget _buildParticipantCard\(\{.*?(?=\n\n|\Z)', m2, grid, flags=re.DOTALL)
grid = re.sub(r'  Widget _buildAvatarTile\(\{.*?(?=\n\n|\Z)', m3, grid, flags=re.DOTALL)
grid = re.sub(r'  Widget _buildNetworkQualityIndicator\(\{.*?(?=\n\n|\Z)', m4, grid, flags=re.DOTALL)
# also remove the rogue buildToolOptionCard and buildUniformControlButton if present
grid = re.sub(r'  \}\)( \{)?\s*final isCompactLandscape.*?\}\n\n', '', grid, flags=re.DOTALL)

with open('lib/features/talaqqi/screens/private_talaqqi_video_grid.dart', 'w', encoding='utf-8') as f:
    f.write(grid)
print("Fixed grid!")
