"""Store an OpenRouter key only in the private backend environment file."""
import getpass,re
from pathlib import Path
key=getpass.getpass('OpenRouter API key (hidden): ').strip()
if not key.startswith('sk-or-v1-') or len(key)<40 or not re.fullmatch(r'[A-Za-z0-9_-]+',key):raise SystemExit('Expected an OpenRouter key; configuration unchanged.')
p=Path(__file__).with_name('.env.local');s=p.read_text() if p.exists() else ''
s=re.sub(r'^OPENROUTER_API_KEY=.*\n?','',s,flags=re.MULTILINE)
p.write_text(s.rstrip()+"\nOPENROUTER_API_KEY='"+key+"'\n");p.chmod(0o600)
print('Backend AI key saved. Restart this project’s backend. The key was not added to the app.')
