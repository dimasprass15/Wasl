import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# EXTRACT _buildNetworkStatusBanner
match = re.search(r'Widget _buildNetworkStatusBanner\(\) \{.*?^\s*\}\s*$', content, re.MULTILINE | re.DOTALL)
if not match:
    print("Cannot find _buildNetworkStatusBanner")
    exit(1)
banner_code = match.group(0)

banner_class = '''
class TalaqqiNetworkBanner extends StatelessWidget {
  final bool isLocalReconnecting;
  final bool isTeacherReconnecting;
  final int teacherDisconnectedSeconds;
  final bool isTeacherTemporaryAway;

  const TalaqqiNetworkBanner({
    super.key,
    required this.isLocalReconnecting,
    required this.isTeacherReconnecting,
    required this.teacherDisconnectedSeconds,
    required this.isTeacherTemporaryAway,
  });

  @override
''' + banner_code.replace('Widget _buildNetworkStatusBanner()', 'Widget build(BuildContext context)')

replacements = {
    '_isLocalReconnecting': 'isLocalReconnecting',
    '_isTeacherReconnecting': 'isTeacherReconnecting',
    '_teacherDisconnectedSeconds': 'teacherDisconnectedSeconds',
    '_isTeacherTemporaryAway': 'isTeacherTemporaryAway',
}
for old, new in replacements.items():
    banner_class = banner_class.replace(old, new)

imports = '''import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

'''
with open(r'd:\Tahseena\wasl\lib\features\talaqqi\widgets\talaqqi_network_banner.dart', 'w', encoding='utf-8') as f:
    f.write(imports + banner_class)

# PATCH halaqoh_talaqqi_screen.dart
if "import '../widgets/talaqqi_network_banner.dart';" not in content:
    content = content.replace("import '../widgets/talaqqi_top_header.dart';", "import '../widgets/talaqqi_top_header.dart';\nimport '../widgets/talaqqi_network_banner.dart';")

content = re.sub(r'Widget _buildNetworkStatusBanner\(\) \{.*?^\s*\}\s*$', '', content, flags=re.MULTILINE | re.DOTALL)

call_params = '''TalaqqiNetworkBanner(
  isLocalReconnecting: _isLocalReconnecting,
  isTeacherReconnecting: _isTeacherReconnecting,
  teacherDisconnectedSeconds: _teacherDisconnectedSeconds,
  isTeacherTemporaryAway: _isTeacherTemporaryAway,
)'''

content = content.replace('_buildNetworkStatusBanner()', call_params)

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
print("Network banner extracted and patched!")
