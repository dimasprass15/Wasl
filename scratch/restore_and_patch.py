import subprocess

# 1. Get original content
content = subprocess.check_output(['git', 'show', 'HEAD:lib/features/talaqqi/screens/halaqoh_talaqqi_screen.dart']).decode('utf-8')

# 2. Re-apply imports
content = content.replace("import 'package:flutter/material.dart';", "import 'package:flutter/material.dart';\nimport '../widgets/talaqqi_call_controls.dart';\nimport '../widgets/talaqqi_top_header.dart';\nimport '../widgets/talaqqi_network_banner.dart';")

# 3. Helper to replace method block
def replace_method(text, method_start_str, replacement_str):
    start_idx = text.find(method_start_str)
    if start_idx == -1: return text
    
    brace_count = 0
    in_method = False
    end_idx = -1
    
    for i in range(start_idx, len(text)):
        if text[i] == '{':
            brace_count += 1
            in_method = True
        elif text[i] == '}':
            brace_count -= 1
            
        if in_method and brace_count == 0:
            end_idx = i + 1
            break
            
    if end_idx != -1:
        # Also remove any leading/trailing whitespace
        while text[start_idx-1] in (' ', '\t', '\n', '\r'):
            start_idx -= 1
        while end_idx < len(text) and text[end_idx] in (' ', '\t', '\n', '\r'):
            end_idx += 1
            
        # Leave a couple of newlines
        return text[:start_idx] + '\n\n' + text[end_idx:]
    return text

# 4. Remove methods
content = replace_method(content, 'Widget _buildCallControls(BuildContext context) {', '')
content = replace_method(content, 'Widget _buildUniformControlButton({', '')
content = replace_method(content, 'Widget _buildTopHeader(BuildContext context) {', '')
content = replace_method(content, 'Widget _buildNetworkStatusBanner() {', '')

# 5. Replace call sites
call_ctrl = '''TalaqqiCallControls(
  isGuru: widget.isGuru,
  classType: widget.classType,
  isMicOn: _isMicOn,
  toggleMic: _toggleMic,
  isCameraLoading: _isCameraLoading,
  isCameraOn: _isCameraOn,
  toggleCamera: _toggleCamera,
  isSpotlightedByTeacher: _isSpotlightedByTeacher,
  isMushafOpen: _isMushafOpen,
  canvasMode: _canvasMode,
  sessionPdfsLength: _sessionPdfs.length,
  showTeachingToolsSheet: () => _showTeachingToolsSheet(context),
  isHandRaised: _isHandRaised,
  toggleHandRaise: _toggleHandRaise,
  isSpeakerOn: _isSpeakerOn,
  toggleSpeaker: _toggleSpeaker,
  confirmEndCall: _confirmEndCall,
)'''
content = content.replace('_buildCallControls(context)', call_ctrl)

call_hdr = '''TalaqqiTopHeader(
  isGuru: widget.isGuru,
  classType: widget.classType,
  sessionSecondsNotifier: _sessionSecondsNotifier,
  formatDuration: _formatDuration,
  showHalaqohRosterSheet: _showHalaqohRosterSheet,
  halaqohRosterLength: _halaqohRoster.length,
  isSpotlightedByTeacher: _isSpotlightedByTeacher,
  effectiveOrgId: _effectiveOrgId,
  orgName: widget.orgName,
  guruName: widget.guruName,
)'''
content = content.replace('_buildTopHeader(context)', call_hdr)

call_banner = '''TalaqqiNetworkBanner(
  isLocalReconnecting: _isLocalReconnecting,
  isTeacherReconnecting: _isTeacherReconnecting,
  teacherDisconnectedSeconds: _teacherDisconnectedSeconds,
  isTeacherTemporaryAway: _isTeacherTemporaryAway,
)'''
content = content.replace('_buildNetworkStatusBanner()', call_banner)

with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'w', encoding='utf-8') as f:
    f.write(content)
print("Screen fully restored and patched safely!")
