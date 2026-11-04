import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import yinyue as y


class VoiceTests(unittest.TestCase):
    def test_spoken_text(self):
        value = y.speech_text('## 已完成\n```sh\nrm -rf /\n```\n[检查](https://example.com) **通过**。详见 src/test.py', '主人，')
        self.assertTrue(value.startswith('主人，已完成'))
        for unwanted in ('rm -rf', 'http', 'src/test.py', '**', '##'):
            self.assertNotIn(unwanted, value)
        self.assertEqual(y.speech_text('主人，完成。', '主人，'), '主人，完成。')
        self.assertEqual(y.speech_text('```code```', '主人，'), '')
        self.assertEqual(y.speech_text('3个测试失败，输入/输出不一致。'), '3个测试失败，输入/输出不一致。')
        self.assertLessEqual(len(y.speech_text('测'*500)), 141)

    def test_stop_protocol(self):
        event = {'hook_event_name': 'Stop', 'last_assistant_message': '完成。'}
        self.assertEqual(y.hook_message(event), '完成。')
        for change in ({'hook_event_name': 'SubagentStop'}, {'stop_hook_active': True},
                       {'background_tasks': [{}]}, {'session_crons': [{}]}, {'last_assistant_message': None}):
            self.assertEqual(y.hook_message(dict(event, **change)), '')

    def test_hook_never_blocks_on_failure(self):
        for payload in ('invalid json', json.dumps({'hook_event_name': 'Stop', 'last_assistant_message': '完成。'})):
            with patch('sys.stdin', io.StringIO(payload)), patch('sys.stdout', new_callable=io.StringIO) as out, patch('sys.stderr', new_callable=io.StringIO), patch.object(y, 'speak', side_effect=RuntimeError('audio unavailable')):
                y.run_hook()
                self.assertEqual(json.loads(out.getvalue()), {})

    def test_config_merge_idempotent_and_remove(self):
        for agent, directory, filename in [('codex','.codex','hooks.json'),('claude','.claude','settings.json')]:
            with tempfile.TemporaryDirectory(prefix='voice tests ') as d, patch.dict(os.environ, {'HOME': d, 'CODEX_HOME': str(Path(d)/'.codex'), 'YINYUE_HOME': str(Path(d)/'voice data')}):
                path = Path(d)/directory/filename
                original = {'unrelated': True, 'hooks': {'Stop': [{'hooks': [{'type':'command','command':'echo existing'}]}], 'SessionStart': []}}
                y.write_json(path, original)
                y.integrate(agent); y.integrate(agent)
                data = json.loads(path.read_text())
                self.assertTrue(data['unrelated'])
                self.assertEqual(len(data['hooks']['Stop']), 2)
                self.assertIn('YINYUE_HOME=', data['hooks']['Stop'][1]['hooks'][0]['command'])
                y.integrate(agent, remove=True)
                self.assertEqual(json.loads(path.read_text()), original)
                self.assertTrue(list(path.parent.glob('*.bak')))

    def test_invalid_json_not_overwritten(self):
        with tempfile.TemporaryDirectory() as d, patch.dict(os.environ, {'CODEX_HOME': d}):
            path=Path(d)/'hooks.json'; path.write_text('{broken')
            with self.assertRaises(json.JSONDecodeError): y.integrate('codex')
            self.assertEqual(path.read_text(), '{broken')

    def test_voice_validation(self):
        with self.assertRaises(ValueError): y.add_voice('../escape', Path('missing'), Path('missing'), False)


if __name__ == '__main__': unittest.main()


class BundledVoiceTests(unittest.TestCase):
    def test_new_install_uses_bundled_yinyue(self):
        with tempfile.TemporaryDirectory() as d, patch.dict(os.environ, {'YINYUE_HOME': d}):
            y.configure()
            config=y.read_config()
            self.assertEqual(config['default'], '银月')
            profile=config['voices']['银月']
            import wave
            with wave.open(profile['audio']) as audio:
                self.assertEqual(audio.getframerate(), 24000)
                self.assertEqual(audio.getnchannels(), 1)
                self.assertGreater(audio.getnframes(), 24000)
            self.assertTrue(Path(profile['transcript']).read_text().strip())
            self.assertEqual(config['prefix'], '主人，')

    def test_upgrade_preserves_choice_unless_explicit(self):
        with tempfile.TemporaryDirectory() as d, patch.dict(os.environ, {'YINYUE_HOME': d}):
            y.configure(preset=True)
            config=y.read_config()
            config['prefix']='你好，'
            config['voices']['custom']={'mode':'clone','audio':'private.wav','transcript':'private.txt'}
            config['default']='custom'
            y.write_json(y.home()/'config.json',config)
            y.configure()
            self.assertEqual(y.read_config()['default'],'custom')
            y.configure(select_yinyue=True)
            config=y.read_config()
            self.assertEqual(config['default'],'银月')
            self.assertIn('custom',config['voices'])
            self.assertEqual(config['prefix'],'你好，')
