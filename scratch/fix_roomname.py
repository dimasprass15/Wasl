import re
file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\private_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()
content = content.replace("debugPrint('[Wasl LiveKit] Terhubung ke LiveKit Room: $roomName');", "debugPrint('[Wasl LiveKit] Terhubung ke LiveKit Room: $_effectiveRoomName');")
with open(file_path, 'w', encoding='utf-8') as f:
    f.write(content)
print('Fixed!')
