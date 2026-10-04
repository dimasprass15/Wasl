import re

file_path = r'd:\Tahseena\wasl\lib\features\talaqqi\screens\private_talaqqi_screen.dart'
with open(file_path, 'r', encoding='utf-8') as f:
    content = f.read()

# --- Fix all remaining broken patterns ---
# Pattern: "// SECTION_TITLE\n// ================) {"   -> "// SECTION_TITLE\n// ================\n  METHODSIG {"
# and      "FIELD_DECL;) {"                               -> "FIELD_DECL;\n\n  METHODSIG {"

# Find all remaining ') {' occurrences with context
fixes = [
    # (_buildPortraitSplitMushafStage) - we'll handle via the extractor failing
    # Scan for any remaining ';) {' or '===) {' patterns
]

# Strategy: find all '=====...) {' lines and the closing '}) {' type patterns
lines = content.split('\n')
i = 0
output_lines = []

while i < len(lines):
    line = lines[i]
    
    # Pattern: a line ending with '======) {' means comment had method body incorrectly merged
    if re.search(r'=====+\) \{', line):
        print(f'FOUND comment+brace at line {i+1}: {line.strip()[:80]}')
        # Fix: split the ') {' off
        fixed_comment = re.sub(r'\) \{$', '', line)
        output_lines.append(fixed_comment)
        # The next line is actually body of a method that needs its header
        # We'll mark it for manual fix
        output_lines.append('  // FIXME: MISSING METHOD HEADER HERE')
        i += 1
        continue
    
    # Pattern: a line ending with ';) {' where ';' ends a variable declaration
    # and ') {' starts a method body
    if re.search(r'[;]\) \{$', line) and not re.search(r'(if|while|for|switch)\s*\(', line):
        print(f'FOUND field+brace at line {i+1}: {line.strip()[:80]}')
        fixed_field = re.sub(r'\) \{$', ';', line) + ';'
        # Remove double semicolons
        fixed_field = re.sub(r';;', ';', fixed_field)
        output_lines.append(fixed_field)
        output_lines.append('  // FIXME: MISSING METHOD HEADER HERE')
        i += 1
        continue
    
    output_lines.append(line)
    i += 1

new_content = '\n'.join(output_lines)

with open(file_path, 'w', encoding='utf-8') as f:
    f.write(new_content)

print(f'Done. Lines: {len(output_lines)}')
