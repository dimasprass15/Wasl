import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# Add import
if "import '../widgets/talaqqi_call_controls.dart';" not in content:
    content = content.replace("import 'package:flutter/material.dart';", "import 'package:flutter/material.dart';\nimport '../widgets/talaqqi_call_controls.dart';")

# Delete methods
content = re.sub(r'Widget _buildCallControls\(BuildContext context\) \{.*?^\s*\}\s*$', '', content, flags=re.MULTILINE | re.DOTALL)
content = re.sub(r'Widget _buildUniformControlButton\(\{.*?^\s*\}\s*$', '', content, flags=re.MULTILINE | re.DOTALL)

# Replace call site
call_params = '''TalaqqiCallControls(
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

content = content.replace('_buildCallControls(context)', call_params)

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
print("Screen patched!")
