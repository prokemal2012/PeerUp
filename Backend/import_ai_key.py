"""Import the owner's authorized existing key locally, never into source or app assets."""
import re
from pathlib import Path
root=Path(__file__).resolve().parent
source=Path('/Users/kemaldemirsen/Documents/Codex/2026-08-24/files-pasted-by-the-user-build/.env')
target=root/'.env.local';existing=target.read_text() if target.exists() else ''
if re.search(r'^OPENROUTER_API_KEY=.+',existing,re.MULTILINE):print('Backend already has an AI key.')
else:
    try:match=re.search(r'sk-or-v1-[a-fA-F0-9]{32,}',source.read_text())
    except OSError:match=None
    if not match:raise SystemExit('Previous project key not found. Run Configure AI.command to enter it privately.')
    target.write_text(existing.rstrip()+"\nOPENROUTER_API_KEY='"+match.group()+"'\nOPENROUTER_MODEL='nvidia/nemotron-3.5-super-vl:free'\n");target.chmod(0o600)
    print('AI key imported into private backend configuration. No key was printed or added to the app.')
