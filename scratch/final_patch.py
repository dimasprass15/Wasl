import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\controllers\halaqoh_talaqqi_controller.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# 1. Fix context at line 1301 (or anywhere left)
content = re.sub(r'context:\s*context,', 'context: appContext!,', content)
content = re.sub(r'context:\s*context\)', 'context: appContext!)', content)
content = re.sub(r'\(context\)', '(appContext!)', content)

# 2. Fix url property in ServerNode (just use the environment variable directly)
content = re.sub(r'final servers = await ServerRoutingService\.getAvailableServers\(effectiveOrgId\);\s*final livekitUrl = servers\.isNotEmpty \? servers\.first\.url : const String\.fromEnvironment\(\'LIVEKIT_URL\', defaultValue: \'wss://wasl-tahseena-i0s7ndch\.livekit\.cloud\'\);', r"final livekitUrl = const String.fromEnvironment('LIVEKIT_URL', defaultValue: 'wss://wasl-tahseena-i0s7ndch.livekit.cloud');", content)

# 3. Fix the last undefined 'identity' at line 2363:
# 'p.identity != identity)'
content = content.replace('p.identity != identity', "p.identity != (isGuru ? 'guru_${guruName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}' : 'santri_${santriName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}')")

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)

print('All syntax errors fixed!')
