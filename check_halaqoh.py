import re

with open('pristine_halaqoh.txt', 'r', encoding='utf-8') as f:
    text = f.read()

pattern = r'(?m)^[ \t]*(?:@[\w_]+[ \t]*\n[ \t]*)*(?:///.*?\n[ \t]*)*(?:[\w<>,_]+[ \t]+)+(_\w+)[ \t]*\('
matches = set(re.findall(pattern, text))
print("\n".join(sorted(matches)))
