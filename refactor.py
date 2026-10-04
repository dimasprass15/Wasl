import sys
import os
import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\private_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

mushaf_methods = [
    '_buildMushafWithDrawingCanvas', '_buildWhiteboardContent', '_buildMushafSubHeader',
    '_buildWhiteboardSubHeader', '_buildVersesListView', '_showTeachingToolsSheet',
    '_buildToolOptionCard', '_loadSurahVerses', '_openMushafSelector', '_closeMushafOrWhiteboard',
    '_setCanvasMode', '_togglePdfMode', '_buildPdfViewerStage', '_onPdfSwitched'
]

livekit_methods = [
    '_initLiveKitSFU', '_broadcastLivekitData', '_handleIncomingLivekitData',
    '_toggleCamera', '_toggleMic', '_toggleSpeaker', '_toggleHandRaise'
]

navbar_methods = [
    '_buildTopHeader', '_buildCallControls', '_buildUniformControlButton', '_buildNetworkStatusBanner'
]

video_grid_methods = [
    '_buildTeacherMainStage', '_buildSoloParticipantStage', '_buildDualParticipantsStage',
    '_buildSplitMushafStage', '_buildLandscapeSplitMushafStage', '_buildPortraitSplitMushafStage',
    '_buildAvatarTile', '_buildVideoTrackView', '_buildParticipantCard', '_buildNetworkQualityIndicator'
]

logic_methods = [
    '_toggleControlsVisibility', '_normalizeParticipantKey', '_upsertHalaqohParticipant', '_removeHalaqohParticipant', 
    '_hasLivekitRemoteSantri', '_privatePresentSantriName', '_isPrivateSantriPresent', '_setPrivateOccupied', 
    '_markPrivateSantriPresent', '_clearPrivateSantriLocally', '_schedulePrivateUnlockIfEmpty', '_startTeacherWatchdog', 
    '_recordTeacherHeartbeat', '_recalculateAyahHeights', '_onMushafScroll', '_updateMushafFontSize', '_applyMushafSync', 
    '_applyAnnotationSync', '_applyMushafScrollSync', '_initTalaqqiSessionBinding', '_applyPdfSync', '_onPdfSyncStateChanged', 
    '_broadcastPdfSync', '_onLaserMoved', '_onLaserEnded', '_onStrokeStart', '_onStrokeUpdate', '_onStrokeEnd', '_onStrokeErased', 
    '_undoLastStroke', '_clearAllStrokes', '_onUserInteracted', '_startTimer', '_spotlightStudent', '_muteAllStudents', 
    '_showHalaqohRosterSheet', '_formatDuration', '_showPrivateRoomOccupiedDialog', '_handleSessionEndedByTeacher', '_confirmEndCall', 
    '_isSelfForRole', '_getNameForRole', '_isMicActiveForRole'
]

groups = {
    'mushaf_ext': mushaf_methods,
    'livekit_ext': livekit_methods,
    'navbar': navbar_methods,
    'video_grid': video_grid_methods,
    'logic_ext': logic_methods
}

def extract_method(method_name, text):
    pattern = r'(?:\s*@[\w_]+\s+)?(?:\s*///.*?\n)*\s*(?:Future<[^>]+>|Widget|void|bool|String|int|double|List<[^>]+>)\s+' + method_name + r'\s*\('
    
    match = re.search(pattern, text)
    if not match:
        return None, text
    
    start_idx = match.start()
    
    brace_start = text.find('{', match.end())
    if brace_start == -1:
        arrow_start = text.find('=>', match.end())
        if arrow_start != -1:
            semi = text.find(';', arrow_start)
            if semi != -1:
                end_idx = semi + 1
                return text[start_idx:end_idx], text[:start_idx] + text[end_idx:]
        return None, text

    brace_count = 1
    i = brace_start + 1
    in_string = False
    str_char = ''
    while i < len(text) and brace_count > 0:
        c = text[i]
        
        if c in ['"', "'"]:
            if not in_string:
                in_string = True
                str_char = c
            elif str_char == c and text[i-1] != '\\':
                in_string = False
        
        if not in_string:
            if c == '{':
                brace_count += 1
            elif c == '}':
                brace_count -= 1
                
        i += 1
        
    end_idx = i
    return text[start_idx:end_idx], text[:start_idx] + text[end_idx:]

extracted_groups = {k: [] for k in groups.keys()}

for g_name, m_list in groups.items():
    for m in m_list:
        code, content = extract_method(m, content)
        if code:
            extracted_groups[g_name].append(code)
        else:
            print(f'Method {m} not found or failed to extract')

dir_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens'

for g_name, code_list in extracted_groups.items():
    part_file_path = os.path.join(dir_path, f'private_talaqqi_{g_name}.dart')
    camel_name = ''.join(word.title() for word in g_name.split('_'))
    ext_content = f"part of 'private_talaqqi_screen.dart';\n\nextension _PrivateTalaqqi{camel_name} on _PrivateTalaqqiScreenState {{\n"
    for code in code_list:
        ext_content += '\n' + code + '\n'
    
    ext_content += '\n}\n'
    with open(part_file_path, 'w', encoding='utf-8') as f:
        f.write(ext_content)
    print(f'Created {part_file_path} with {len(code_list)} methods.')

import_end_idx = 0
lines = content.split('\n')
for i, line in enumerate(lines):
    if line.strip().startswith('import '):
        import_end_idx = i

part_directives = []
for g_name in groups.keys():
    part_directives.append(f"part 'private_talaqqi_{g_name}.dart';")

new_lines = lines[:import_end_idx+1] + ['\n'] + part_directives + ['\n'] + lines[import_end_idx+1:]
new_content = '\n'.join(new_lines)

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(new_content)

print(f'Updated private_talaqqi_screen.dart, length is now {len(new_lines)} lines')
