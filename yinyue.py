"""Yinyue: local, on-demand voice announcements. No network during synthesis."""
import argparse
import contextlib
import fcntl
import json
import os
from pathlib import Path
import platform
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

PRESET = 'mlx-community/Qwen3-TTS-12Hz-1.7B-CustomVoice-8bit'
BASE = 'mlx-community/Qwen3-TTS-12Hz-1.7B-Base-8bit'
PRESET_REV = '41d3337e8b7f2843a75841595fc14e4b9a7a4b96'
BASE_REV = 'e7dd0585652209fa0d7783659aad4e8a324de11c'


def home():
    return Path(os.environ.get('YINYUE_HOME', '~/.local/share/yinyue-voice')).expanduser().resolve()


def read_config():
    return json.loads((home() / 'config.json').read_text(encoding='utf-8'))


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent, delete=False) as f:
        json.dump(value, f, ensure_ascii=False, indent=2)
        temp = Path(f.name)
    try:
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def check_machine():
    if sys.platform != 'darwin' or platform.machine() != 'arm64':
        raise RuntimeError('Audio synthesis currently requires an Apple Silicon Mac.')


def configure(preset=False, select_yinyue=False):
    config_path = home() / 'config.json'
    config = read_config() if config_path.exists() else {
        'enabled': True, 'default': 'Serena' if preset else '银月', 'prefix': '主人，', 'max_chars': 140, 'voices': {}}
    assets = Path(__file__).resolve().with_name('yinyue_assets')
    target = home() / 'bundled' / 'yinyue'
    target.mkdir(parents=True, exist_ok=True)
    for filename in ('reference.wav', 'transcript.txt'):
        shutil.copy2(assets / filename, target / filename)
    voices = config['voices']
    config.setdefault('enabled', True)
    for name in ('Serena', 'Vivian'):
        voices.setdefault(name, {'mode': 'preset', 'speaker': name.lower()})
    profile = {'mode': 'clone', 'audio': str(target / 'reference.wav'),
               'transcript': str(target / 'transcript.txt')}
    if select_yinyue:
        voices['银月'] = profile
        config['default'] = '银月'
    else:
        voices.setdefault('银月', profile)
    write_json(config_path, config)


def model_ready(target):
    return all((target / name).is_file() for name in (
        'config.json', 'model.safetensors', 'tokenizer_config.json', 'vocab.json',
        'speech_tokenizer/config.json', 'speech_tokenizer/model.safetensors'))


def setup(preset=False, select_yinyue=False, reuse=False):
    check_machine()
    from huggingface_hub import snapshot_download
    target = home() / ('model-preset' if preset else 'model-base')
    if not (reuse and model_ready(target)):
        snapshot_download(PRESET if preset else BASE, revision=PRESET_REV if preset else BASE_REV, local_dir=target)
    if not model_ready(target):
        raise RuntimeError('Model download incomplete. Please retry.')
    configure(preset, select_yinyue)
    print(f'Model ready: {target}; selected voice: {read_config()["default"]}')


def add_voice(name, audio, transcript, denoise):
    if not re.fullmatch(r'[\w-]{1,40}', name):
        raise ValueError('Voice name: 1–40 letters, digits, Chinese characters, underscores or hyphens.')
    config = read_config()
    if name in config['voices']:
        raise ValueError('Voice already exists; choose a new name.')
    text = transcript.read_text(encoding='utf-8').strip()
    if not text or not audio.is_file():
        raise ValueError('A recording and its nonempty, accurate transcript are required.')
    if not shutil.which('ffmpeg'):
        raise RuntimeError('Install ffmpeg first: brew install ffmpeg')
    directory = home() / 'voices' / name
    directory.mkdir(parents=True, exist_ok=False)
    try:
        cmd = ['ffmpeg', '-nostdin', '-v', 'error', '-n', '-i', str(audio), '-ar', '24000', '-ac', '1']
        if denoise:
            cmd += ['-af', 'afftdn=nr=15:nf=-30:tn=1']
        subprocess.run(cmd + [str(directory / 'reference.wav')], check=True, timeout=120)
        (directory / 'transcript.txt').write_text(text, encoding='utf-8')
        config['voices'][name] = {'mode': 'clone', 'audio': str(directory / 'reference.wav'),
                                  'transcript': str(directory / 'transcript.txt')}
        config['default'] = name
        write_json(home() / 'config.json', config)
    except Exception:
        shutil.rmtree(directory)
        raise
    print(f'Voice saved and selected: {name}. Clone mode needs: yinyue setup --clone')


def speech_text(text, prefix='', limit=140):
    if not isinstance(text, str):
        raise ValueError('Speech text must be a string.')
    text = re.sub(r'```.*?```', '', text, flags=re.S)
    text = re.sub(r'`[^`]*`', '', text)
    text = re.sub(r'!?\[([^\]]*)\]\([^)]*\)', r'\1', text)
    text = re.sub(r'https?://\S+', '', text)
    text = re.sub(r'(?:[A-Za-z0-9_.-]+/)+[\w./-]+', '', text)
    text = re.sub(r'^\s*(?:#{1,6}\s+|[>*|]\s*|[-+]\s+|\d+[.)]\s+)', '', text, flags=re.M)
    text = re.sub(r'[*_~|]', '', text)
    text = re.sub(r'\s+', ' ', text).strip()
    if not text:
        return ''
    if prefix and not text.startswith(prefix.rstrip('，,。:： ')):
        text = prefix + text
    if len(text) > limit:
        text = text[:limit].rstrip('，,：:；; ') + '。'
    return text


def allowed(ticket):
    config = read_config()
    return config.get('enabled', True) is True and config.get('muteID') == ticket


def play(path, ticket):
    if not allowed(ticket):
        return
    with subprocess.Popen(['/usr/bin/afplay', str(path)]) as player:
        try:
            deadline = time.monotonic() + 180
            while player.poll() is None:
                if not allowed(ticket):
                    return
                if time.monotonic() > deadline:
                    raise subprocess.TimeoutExpired(player.args, 180)
                time.sleep(0.1)
            if player.returncode:
                raise subprocess.CalledProcessError(player.returncode, player.args)
        finally:
            if player.poll() is None:
                player.terminate()


def selected_voice(config, client=None):
    choices = config.get('client_voices')
    choice = choices.get(client) if isinstance(choices, dict) and client else None
    if isinstance(choice, str) and choice in config['voices']:
        return choice
    return config['default']


def speak(text, voice=None, output=None, client=None):
    # Explicit file exports (including local previews) never play audio here.
    config = read_config()
    if output is None and config.get('enabled', True) is not True:
        return
    check_machine()
    ticket = config.get('muteID')
    with (home() / 'speech.lock').open('a') as lock:
        while output is not None or allowed(ticket):
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                break
            except BlockingIOError:
                time.sleep(.2)
        else:
            return
        config = read_config()
        if output is None and (not config.get('enabled', True) or config.get('muteID') != ticket):
            return
        text = speech_text(text, config.get('prefix', ''), int(config.get('max_chars', 140)))
        if text:
            render(text, config['voices'][voice or selected_voice(config, client)], output, ticket)


def render(text, profile, output, ticket):
    model_path = home() / ('model-base' if profile['mode'] == 'clone' else 'model-preset')
    if not model_ready(model_path):
        raise RuntimeError('Download the selected model first: yinyue setup' + ('' if profile['mode'] == 'clone' else ' --preset'))
    os.environ['HF_HUB_OFFLINE'] = '1'
    os.environ['TRANSFORMERS_OFFLINE'] = '1'
    import numpy as np
    from scipy.io import wavfile
    from mlx_audio.tts.utils import load_model
    model = load_model(str(model_path))
    kwargs = {'text': text, 'lang_code': 'chinese', 'max_tokens': 1600}
    if profile['mode'] == 'clone':
        kwargs.update(ref_audio=profile['audio'], ref_text=Path(profile['transcript']).read_text(encoding='utf-8'))
    else:
        kwargs.update(voice=profile['speaker'])
    chunks = [np.asarray(r.audio) for r in model.generate(**kwargs)]
    audio = np.concatenate(chunks)
    if not np.isfinite(audio).all() or np.max(np.abs(audio)) < .001:
        raise RuntimeError('No valid speech generated.')
    if output:
        with Path(output).open('xb') as f:
            wavfile.write(f, model.sample_rate, audio.astype(np.float32))
    else:
        with tempfile.TemporaryDirectory(prefix='yinyue-') as directory:
            path = Path(directory) / 'speech.wav'
            wavfile.write(path, model.sample_rate, audio.astype(np.float32))
            play(path, ticket)


def preview(name):
    if not re.fullmatch(r'[\w-]{1,40}', name) or name not in read_config()['voices']:
        raise ValueError('Unknown voice')
    directory = home() / 'previews'
    directory.mkdir(mode=0o700, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=directory) as work:
        dest = Path(work) / 'sample.wav'
        speak('你好，这就是我的播报声音。', name, dest)
        dest.replace(directory / (name + '.wav'))


def hook_message(event):
    if event.get('hook_event_name') != 'Stop' or event.get('stop_hook_active'):
        return ''
    if event.get('background_tasks') or event.get('session_crons'):
        return ''
    return speech_text(event.get('last_assistant_message') or '')


def run_hook(client=None):
    # Hooks are advisory: never block or continue the agent on audio failure.
    try:
        event = json.loads(sys.stdin.read(1048576))
        text = hook_message(event)
        if text:
            with contextlib.redirect_stdout(sys.stderr):
                speak(text, client=client or legacy_client(hook_command()))
    except Exception as exc:
        print(f'yinyue: {exc}', file=sys.stderr)
    print('{}')


def hook_path(agent):
    if agent == 'codex':
        return Path(os.environ.get('CODEX_HOME', str(Path.home() / '.codex'))) / 'hooks.json'
    return Path.home() / '.claude' / 'settings.json'


def hook_command(client=None):
    base = shlex.join(['env', f'YINYUE_HOME={home()}', sys.executable, str(Path(__file__).resolve()), 'hook'])
    return tagged_command(base, client)


def tagged_command(base, client):
    if client is None:
        return base
    if client not in ('codex', 'claude'):
        raise ValueError('Unknown client')
    return base + ' --client ' + client


def legacy_client(command):
    """A pre-0.4 hook is identifiable if installed in exactly one client."""
    matches = []
    for client in ('codex', 'claude'):
        try:
            settings = json.loads(hook_path(client).read_text(encoding='utf-8'))
            groups = settings.get('hooks', {}).get('Stop', [])
            if any(item.get('command') == command for group in groups for item in group.get('hooks', [])):
                matches.append(client)
        except (OSError, ValueError, TypeError, AttributeError):
            continue
    return matches[0] if len(matches) == 1 else None


def integrate(agent, remove=False, *, base=None):
    path = hook_path(agent)
    if remove and not path.exists():
        return
    data = json.loads(path.read_text(encoding='utf-8')) if path.exists() else {}
    hooks = data.setdefault('hooks', {})
    groups = hooks.get('Stop', [])
    base = base or hook_command()
    command = tagged_command(base, agent)
    # Only touch this installation. Never trim unrelated or empty groups.
    updated = []
    found = False
    for group in groups:
        original = group.get('hooks', [])
        rest = [h for h in original if h.get('command') not in (base, command)]
        if len(rest) == len(original):
            updated.append(group)
        else:
            found = True
            if rest:
                updated.append(dict(group, hooks=rest))
    if not remove:
        updated.append({'hooks': [{'type': 'command', 'command': command, 'timeout': 300}]})
    if (remove and not found) or updated == groups:
        return
    hooks['Stop'] = updated
    if path.exists():
        shutil.copy2(path, path.with_name(path.name + f'.yinyue-{time.time_ns()}.bak'))
    write_json(path, data)
    print(f'{"Removed" if remove else "Installed"} Stop hook: {path}')
    if not remove:
        print('Review/trust the hook in /hooks and reopen your client. Do not also use rule-based speech.')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest='cmd', required=True)
    s = sub.add_parser('setup')
    s.add_argument('--reuse', action='store_true', help='Use already installed model files if present')
    modes = s.add_mutually_exclusive_group()
    modes.add_argument('--clone', action='store_true', help='Legacy alias for default Base download')
    modes.add_argument('--preset', action='store_true', help='Download optional Serena preset model')
    modes.add_argument('--yinyue', action='store_true', help='Select bundled Yinyue, including existing installations')
    v = sub.add_parser('voice'); v.add_argument('name'); v.add_argument('--audio', required=True, type=Path)
    v.add_argument('--transcript', required=True, type=Path); v.add_argument('--denoise', action='store_true')
    s = sub.add_parser('speak'); s.add_argument('--file', required=True, type=Path)
    s.add_argument('--voice'); s.add_argument('--output', type=Path)
    s.add_argument('--client', choices=['codex', 'claude'])
    sub.add_parser('preview').add_argument('name')
    for name in ('hook', 'hook-command'):
        sub.add_parser(name).add_argument('--client', choices=['codex', 'claude'])
    i = sub.add_parser('integrate'); i.add_argument('agent', choices=['codex', 'claude']); i.add_argument('--remove', action='store_true')
    args = p.parse_args()
    if args.cmd == 'hook':
        run_hook(args.client); return
    try:
        if args.cmd == 'setup': setup(args.preset, args.yinyue, args.reuse)
        elif args.cmd == 'preview': preview(args.name)
        elif args.cmd == 'hook-command': print(hook_command(args.client))
        elif args.cmd == 'voice': add_voice(args.name, args.audio, args.transcript, args.denoise)
        elif args.cmd == 'speak': speak(args.file.read_text(encoding='utf-8'), args.voice, args.output, args.client)
        elif args.cmd == 'integrate': integrate(args.agent, args.remove)
    except Exception as exc:
        p.exit(1, f'yinyue: {exc}\n')


if __name__ == '__main__':
    main()
