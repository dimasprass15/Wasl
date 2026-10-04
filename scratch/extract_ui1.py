import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# EXTRACT _buildUniformControlButton
match_btn = re.search(r'Widget _buildUniformControlButton\(\{.*?^\s*\}\s*$', content, re.MULTILINE | re.DOTALL)
if not match_btn:
    print("Cannot find _buildUniformControlButton")
    exit(1)
btn_code = match_btn.group(0)

# Convert to StatelessWidget
btn_class = '''
class UniformControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isActive;
  final Color activeColor;
  final LinearGradient? activeGradient;
  final VoidCallback onTap;
  final double? height;

  const UniformControlButton({
    super.key,
    required this.icon,
    required this.label,
    required this.isActive,
    required this.activeColor,
    this.activeGradient,
    required this.onTap,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final isCompactLandscape = MediaQuery.of(context).orientation == Orientation.landscape &&
        MediaQuery.of(context).size.height < 560;
    final buttonHeight = height ?? (isCompactLandscape ? 42.0 : 48.0);
    final iconSize = isCompactLandscape ? 16.0 : 18.0;
    final fontSize = isCompactLandscape ? 8.5 : 9.5;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: buttonHeight,
          decoration: BoxDecoration(
            gradient: isActive ? activeGradient : null,
            color: isActive ? null : Colors.white.withOpacity(0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? activeColor.withOpacity(0.45)
                  : Colors.white.withOpacity(0.12),
              width: 1.1,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: activeColor.withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: iconSize,
                color: isActive ? Colors.white : Colors.white70,
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      color: isActive ? Colors.white : Colors.white70,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
'''

# EXTRACT _buildCallControls
match_ctrl = re.search(r'Widget _buildCallControls\(BuildContext context\) \{.*?^\s*\}\s*$', content, re.MULTILINE | re.DOTALL)
if not match_ctrl:
    print("Cannot find _buildCallControls")
    exit(1)
ctrl_code = match_ctrl.group(0)

# Replace _buildUniformControlButton with UniformControlButton
ctrl_code = ctrl_code.replace('_buildUniformControlButton', 'UniformControlButton')

# Convert to StatelessWidget
ctrl_class = '''
class TalaqqiCallControls extends StatelessWidget {
  final bool isGuru;
  final String classType;
  final bool isMicOn;
  final VoidCallback toggleMic;
  final bool isCameraLoading;
  final bool isCameraOn;
  final VoidCallback toggleCamera;
  final bool isSpotlightedByTeacher;
  final bool isMushafOpen;
  final TalaqqiCanvasMode canvasMode;
  final int sessionPdfsLength;
  final VoidCallback showTeachingToolsSheet;
  final bool isHandRaised;
  final VoidCallback toggleHandRaise;
  final bool isSpeakerOn;
  final VoidCallback toggleSpeaker;
  final VoidCallback confirmEndCall;

  const TalaqqiCallControls({
    super.key,
    required this.isGuru,
    required this.classType,
    required this.isMicOn,
    required this.toggleMic,
    required this.isCameraLoading,
    required this.isCameraOn,
    required this.toggleCamera,
    required this.isSpotlightedByTeacher,
    required this.isMushafOpen,
    required this.canvasMode,
    required this.sessionPdfsLength,
    required this.showTeachingToolsSheet,
    required this.isHandRaised,
    required this.toggleHandRaise,
    required this.isSpeakerOn,
    required this.toggleSpeaker,
    required this.confirmEndCall,
  });

  @override
''' + ctrl_code.replace('Widget _buildCallControls(BuildContext context)', 'Widget build(BuildContext context)')

# Fix all the variable references in ctrl_class
replacements = {
    'widget.isGuru': 'isGuru',
    'widget.classType': 'classType',
    '_isMicOn': 'isMicOn',
    '_toggleMic': 'toggleMic',
    '_isCameraLoading': 'isCameraLoading',
    '_isCameraOn': 'isCameraOn',
    '_toggleCamera': 'toggleCamera',
    '_isSpotlightedByTeacher': 'isSpotlightedByTeacher',
    '_isMushafOpen': 'isMushafOpen',
    '_canvasMode': 'canvasMode',
    '_sessionPdfs.length': 'sessionPdfsLength',
    '() => _showTeachingToolsSheet(context)': 'showTeachingToolsSheet',
    '_isHandRaised': 'isHandRaised',
    '_toggleHandRaise': 'toggleHandRaise',
    '_isSpeakerOn': 'isSpeakerOn',
    '_toggleSpeaker': 'toggleSpeaker',
    '_confirmEndCall': 'confirmEndCall',
}

for old, new in replacements.items():
    ctrl_class = ctrl_class.replace(old, new)


# Write to new file
imports = '''import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/constants/app_colors.dart';
import '../screens/halaqoh_talaqqi_screen.dart' show TalaqqiCanvasMode; // Assume enum is exported or exists

'''
with open(r'd:\Tahseena\wasl\lib\features\talaqqi\widgets\talaqqi_call_controls.dart', 'w', encoding='utf-8') as f:
    f.write(imports + btn_class + '\n' + ctrl_class)

print("Widgets extracted!")
