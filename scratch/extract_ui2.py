import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# EXTRACT _buildTopHeader
match_hdr = re.search(r'Widget _buildTopHeader\(.*?^\s*\}\s*$', content, re.MULTILINE | re.DOTALL)
if not match_hdr:
    print("Cannot find _buildTopHeader")
    exit(1)
hdr_code = match_hdr.group(0)

# Convert to StatelessWidget
hdr_class = '''
class TalaqqiTopHeader extends StatelessWidget {
  final bool isGuru;
  final String classType;
  final ValueNotifier<int> sessionSecondsNotifier;
  final String Function(int) formatDuration;
  final VoidCallback showHalaqohRosterSheet;
  final int halaqohRosterLength;
  final bool isSpotlightedByTeacher;
  final String effectiveOrgId;
  final String orgName;
  final String guruName;

  const TalaqqiTopHeader({
    super.key,
    required this.isGuru,
    required this.classType,
    required this.sessionSecondsNotifier,
    required this.formatDuration,
    required this.showHalaqohRosterSheet,
    required this.halaqohRosterLength,
    required this.isSpotlightedByTeacher,
    required this.effectiveOrgId,
    required this.orgName,
    required this.guruName,
  });

  @override
''' + hdr_code.replace('Widget _buildTopHeader(BuildContext context)', 'Widget build(BuildContext context)')

# Fix all the variable references
replacements = {
    'widget.isGuru': 'isGuru',
    'widget.classType': 'classType',
    'widget.orgName': 'orgName',
    'widget.guruName': 'guruName',
    '_sessionSecondsNotifier': 'sessionSecondsNotifier',
    '_formatDuration': 'formatDuration',
    '_showHalaqohRosterSheet': 'showHalaqohRosterSheet',
    '_halaqohRoster.length': 'halaqohRosterLength',
    '_isSpotlightedByTeacher': 'isSpotlightedByTeacher',
    '_effectiveOrgId': 'effectiveOrgId',
    '_effectiveClassType': 'classType',
}

for old, new in replacements.items():
    hdr_class = hdr_class.replace(old, new)


imports = '''import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:wasl/core/constants/app_colors.dart';
import 'package:wasl/features/teacher/widgets/share_class_modal.dart';

'''
with open(r'd:\Tahseena\wasl\lib\features\talaqqi\widgets\talaqqi_top_header.dart', 'w', encoding='utf-8') as f:
    f.write(imports + hdr_class)

# PATCH halaqoh_talaqqi_screen.dart
if "import '../widgets/talaqqi_top_header.dart';" not in content:
    content = content.replace("import '../widgets/talaqqi_call_controls.dart';", "import '../widgets/talaqqi_call_controls.dart';\nimport '../widgets/talaqqi_top_header.dart';")

content = re.sub(r'Widget _buildTopHeader\(.*?^\s*\}\s*$', '', content, flags=re.MULTILINE | re.DOTALL)

call_params = '''TalaqqiTopHeader(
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

content = content.replace('_buildTopHeader(context)', call_params)

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
print("TopHeader extracted and patched!")
