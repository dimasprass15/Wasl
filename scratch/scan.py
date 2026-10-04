with open(r'd:\Tahseena\wasl\lib\features\talaqqi\screens\halaqoh_talaqqi_screen.dart', 'r', encoding='utf-8') as f:
    lines = f.readlines()
print(f'Total lines: {len(lines)}')
results = []
for i, line in enumerate(lines):
    if any(x in line for x in ['import ', 'Widget _build', 'class ', 'PipHelper', 'isTemporaryAway', 'ShareClassModal']):
        results.append(f'{i+1}: {line.rstrip()}')
for r in results[:80]:
    print(r)
