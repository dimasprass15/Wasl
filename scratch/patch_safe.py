import re

with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'r', encoding='utf-8') as f:
    content = f.read()

# ADD IMPORTS
if "import '../widgets/talaqqi_call_controls.dart';" not in content:
    content = content.replace("import 'package:flutter/material.dart';", "import 'package:flutter/material.dart';\nimport '../widgets/talaqqi_call_controls.dart';\nimport '../widgets/talaqqi_top_header.dart';\nimport '../widgets/talaqqi_network_banner.dart';")

# REMOVE PIP
content = content.replace("import '../../../core/utils/pip_helper.dart';", "")
content = re.sub(r'\s*await PipHelper\.enterPipMode\(\);', '', content)
content = re.sub(r'\s*await PipHelper\.exitPipMode\(\);', '', content)

# REMOVE SHARE MODAL
content = content.replace("import '../../teacher/widgets/share_class_modal.dart';", "")

# FIX isTemporaryAway
content = content.replace(", isTemporaryAway: _isTemporaryAway", "")
content = content.replace("isTemporaryAway: _isTemporaryAway", "")

# REPLACE CALL SITES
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
print('Re-patched call sites safely!')
