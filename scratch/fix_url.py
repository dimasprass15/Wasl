import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\controllers\halaqoh_talaqqi_controller.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# Replace the static livekitUrl logic with data['livekitUrl']
content = content.replace(
    "final livekitUrl = const String.fromEnvironment('LIVEKIT_URL', defaultValue: 'wss://wasl-tahseena-i0s7ndch.livekit.cloud');",
    "final livekitUrl = data['livekitUrl'] ?? const String.fromEnvironment('LIVEKIT_URL', defaultValue: 'wss://wasl-tahseena-i0s7ndch.livekit.cloud');"
)

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
