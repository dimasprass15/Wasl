import os
import re
import glob

def extract_methods(content, methods_to_find):
    extracted = {}
    remaining_content = content
    
    for method_name in methods_to_find:
        pattern = r'(?m)^[ \t]*(?:@[\w_]+[ \t]*\n[ \t]*)*(?:///.*?\n[ \t]*)*(?:[\w<>,_]+[ \t]+)*' + re.escape(method_name) + r'[ \t]*\('
        
        match = re.search(pattern, remaining_content)
        if not match:
            print(f"Warning: {method_name} not found!")
            continue
            
        start_idx = match.start()
        
        brace_start = remaining_content.find('{', match.end())
        arrow_start = remaining_content.find('=>', match.end())
        
        if arrow_start != -1 and (brace_start == -1 or arrow_start < brace_start):
            semi = remaining_content.find(';', arrow_start)
            if semi != -1:
                end_idx = semi + 1
                extracted[method_name] = remaining_content[start_idx:end_idx]
                remaining_content = remaining_content[:start_idx] + remaining_content[end_idx:]
            continue
            
        if brace_start == -1:
            print(f"Warning: {method_name} has no body!")
            continue
            
        brace_count = 0
        i = brace_start
        in_string = False
        str_char = ''
        in_line_comment = False
        in_block_comment = False
        
        while i < len(remaining_content):
            c = remaining_content[i]
            next_c = remaining_content[i+1] if i+1 < len(remaining_content) else ''
            
            if in_line_comment:
                if c == '\n':
                    in_line_comment = False
            elif in_block_comment:
                if c == '*' and next_c == '/':
                    in_block_comment = False
                    i += 1
            elif in_string:
                if c == '\\':
                    i += 1
                elif c == str_char:
                    in_string = False
            else:
                if c == '/' and next_c == '/':
                    in_line_comment = True
                    i += 1
                elif c == '/' and next_c == '*':
                    in_block_comment = True
                    i += 1
                elif c in ["'", '"']:
                    in_string = True
                    str_char = c
                elif c == '{':
                    brace_count += 1
                elif c == '}':
                    brace_count -= 1
                    if brace_count == 0:
                        end_idx = i + 1
                        extracted[method_name] = remaining_content[start_idx:end_idx]
                        remaining_content = remaining_content[:start_idx] + remaining_content[end_idx:]
                        break
            i += 1
            
    return extracted, remaining_content

def process_file(source_txt_path, target_dart_path, class_name, groups, prefix):
    with open(source_txt_path, 'r', encoding='utf-8') as f:
        content = f.read()
        
    all_methods = []
    for m_list in groups.values():
        all_methods.extend(m_list)
        
    extracted, new_content = extract_methods(content, all_methods)
    
    dir_path = os.path.dirname(target_dart_path)
    
    part_directives = []
    for g_name, m_list in groups.items():
        part_file_path = os.path.join(dir_path, f'{prefix}_{g_name}.dart')
        camel_name = ''.join(word.title() for word in g_name.split('_'))
        
        ext_content = f"part of '{prefix}_screen.dart';\n\nextension _{class_name}{camel_name} on _{class_name}State {{\n"
        
        count = 0
        for m in m_list:
            if m in extracted:
                ext_content += '\n' + extracted[m] + '\n'
                count += 1
        
        ext_content += '\n}\n'
        with open(part_file_path, 'w', encoding='utf-8') as f:
            f.write(ext_content)
        print(f'Created {part_file_path} with {count} methods.')
        part_directives.append(f"part '{prefix}_{g_name}.dart';")
        
    lines = new_content.split('\n')
    import_end_idx = 0
    for i, line in enumerate(lines):
        if line.strip().startswith('import '):
            import_end_idx = i
            
    new_lines = lines[:import_end_idx+1] + ['\n'] + part_directives + ['\n'] + lines[import_end_idx+1:]
    
    with open(target_dart_path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(new_lines))
    print(f'Updated {target_dart_path}')

# Clean up existing _ext.dart files to avoid orphans
for f in glob.glob('lib/features/talaqqi/screens/*_ext.dart'):
    os.remove(f)
for f in glob.glob('lib/features/talaqqi/screens/*_navbar.dart'):
    os.remove(f)
for f in glob.glob('lib/features/talaqqi/screens/*_video_grid.dart'):
    os.remove(f)
for f in glob.glob('lib/features/talaqqi/screens/*_sidebar.dart'):
    os.remove(f)

private_groups = {
    'mushaf_ext': [
        '_buildMushafWithDrawingCanvas', '_buildWhiteboardContent', '_buildMushafSubHeader',
        '_buildWhiteboardSubHeader', '_buildVersesListView', '_showTeachingToolsSheet',
        '_buildToolOptionCard', '_loadSurahVerses', '_openMushafSelector', '_closeMushafOrWhiteboard',
        '_setCanvasMode', '_togglePdfMode', '_buildPdfViewerStage', '_onPdfSwitched'
    ],
    'livekit_ext': [
        '_initLiveKitSFU', '_broadcastLivekitData', '_handleIncomingLivekitData',
        '_toggleCamera', '_toggleMic', '_toggleSpeaker', '_toggleHandRaise'
    ],
    'navbar': [
        '_buildTopHeader', '_buildCallControls', '_buildUniformControlButton', '_buildNetworkStatusBanner'
    ],
    'video_grid': [
        '_buildTeacherMainStage', '_buildSoloParticipantStage', '_buildDualParticipantsStage',
        '_buildSplitMushafStage', '_buildLandscapeSplitMushafStage', '_buildPortraitSplitMushafStage',
        '_buildAvatarTile', '_buildVideoTrackView', '_buildParticipantCard', '_buildNetworkQualityIndicator',
        '_adoptExistingPrivateSantri', '_republishLocalStudentMedia'
    ],
    'logic_ext': [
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
}

halaqoh_groups = {
    'mushaf_ext': [
        '_buildMushafWithDrawingCanvas', '_buildWhiteboardContent', '_buildMushafSubHeader',
        '_buildWhiteboardSubHeader', '_buildVersesListView', '_showTeachingToolsSheet',
        '_buildToolOptionCard', '_loadSurahVerses', '_openMushafSelector', '_closeMushafOrWhiteboard',
        '_setCanvasMode', '_togglePdfMode', '_buildPdfViewerStage', '_onPdfSwitched'
    ],
    'livekit_ext': [
        '_initLiveKitSFU', '_broadcastLivekitData', '_handleIncomingLivekitData',
        '_toggleCamera', '_toggleMic', '_toggleSpeaker', '_toggleHandRaise'
    ],
    'navbar': [
        '_buildTopHeader', '_buildCallControls', '_buildUniformControlButton', '_buildNetworkStatusBanner'
    ],
    'video_grid': [
        '_buildTeacherMainStage', '_buildSoloParticipantStage', '_buildDualParticipantsStage',
        '_buildSplitMushafStage', '_buildLandscapeSplitMushafStage', '_buildPortraitSplitMushafStage',
        '_buildParticipantCard', '_buildNetworkQualityIndicator'
    ],
    'logic_ext': [
        '_toggleControlsVisibility', '_normalizeParticipantKey', '_upsertHalaqohParticipant', '_removeHalaqohParticipant',
        '_recalculateAyahHeights', '_onMushafScroll', '_updateMushafFontSize', '_applyMushafSync', 
        '_applyAnnotationSync', '_applyMushafScrollSync', '_initTalaqqiSessionBinding', '_applyPdfSync', '_onPdfSyncStateChanged', 
        '_broadcastPdfSync', '_onLaserMoved', '_onLaserEnded', '_onStrokeStart', '_onStrokeUpdate', '_onStrokeEnd', '_onStrokeErased', 
        '_undoLastStroke', '_clearAllStrokes', '_onUserInteracted', '_startTimer', '_spotlightStudent', '_muteAllStudents', 
        '_showHalaqohRosterSheet', '_formatDuration', '_handleSessionEndedByTeacher', '_confirmEndCall', 
        '_isSelfForRole', '_getNameForRole', '_isMicActiveForRole', '_applyHalaqohStudentLeave',
        '_isSameHalaqohParticipant', '_isSpotlightedParticipant', '_recordTeacherHeartbeat', '_rosterHasParticipant',
        '_showHalaqohRoomFullDialog', '_startTeacherWatchdog', '_syncHalaqohRosterToSession'
    ]
}

process_file('pristine_private.txt', 'lib/features/talaqqi/screens/private_talaqqi_screen.dart', 'PrivateTalaqqiScreen', private_groups, 'private_talaqqi')
process_file('pristine_halaqoh.txt', 'lib/features/talaqqi/screens/halaqoh_talaqqi_screen.dart', 'HalaqohTalaqqiScreen', halaqoh_groups, 'halaqoh_talaqqi')
