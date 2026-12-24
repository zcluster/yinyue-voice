import fcntl
import hashlib
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import yinyue as y


class MenuTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(prefix='voice app ')
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.enterContext(patch.dict(os.environ, {'YINYUE_HOME': folder.name, 'CODEX_HOME': folder.name}))
        self.enterContext(patch.object(y, 'check_machine'))
        self.render = self.enterContext(patch.object(y, 'render'))
        y.configure()

    def update(self, **options):
        y.write_json(self.root / 'config.json', dict(y.read_config(), **options))

    def test_public_voice_list_and_reference(self):
        config = y.read_config()
        self.assertEqual(set(config['voices']), {'银月', 'Serena', 'Vivian'})
        self.assertTrue(config['enabled'])
        self.assertEqual(config['default'], '银月')
        data = Path(config['voices']['银月']['audio']).read_bytes()
        self.assertEqual(hashlib.sha256(data).hexdigest(), 'a685d1695123a6bee2ec4b4824e1edeaa9d5331e1856006e33f395707eb51ba0')

    def test_app_and_hook_share_mute(self):
        self.update(enabled=False)
        y.speak('不播放')
        with patch('sys.stdin', io.StringIO(json.dumps({'hook_event_name':'Stop', 'last_assistant_message':'完成。'}))), patch('sys.stdout', new_callable=io.StringIO) as out:
            y.run_hook()
            self.assertEqual(json.loads(out.getvalue()), {})
        self.render.assert_not_called()
        self.assertFalse((self.root / 'speech.lock').exists())

    def test_voice_switch_while_muted_and_preset_install(self):
        self.update(enabled=False, default='Vivian', muteID='muted')
        y.configure(preset=True)
        self.assertFalse(y.read_config()['enabled'])
        self.update(enabled=True)
        y.speak('已完成。')
        self.render.assert_called_once_with('主人，已完成。', {'mode':'preset','speaker':'vivian'}, None, 'muted')

    def test_off_on_cancels_waiting_jobs(self):
        with (self.root / 'speech.lock').open('a') as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            def toggle(_):
                self.update(enabled=False, muteID='changed')
                self.update(enabled=True)
                fcntl.flock(lock, fcntl.LOCK_UN)
            with patch.object(y.time, 'sleep', side_effect=toggle):
                y.speak('已完成。')
        self.render.assert_not_called()

    def test_mute_during_render_or_playback(self):
        self.update(enabled=False)
        with patch.object(y.subprocess, 'Popen') as start:
            y.play(Path('unused.wav'), None)
            start.assert_not_called()
            self.update(enabled=True)
            player = start.return_value.__enter__.return_value
            player.poll.return_value = None
            with patch.object(y.time, 'sleep', side_effect=lambda _: self.update(enabled=False)):
                y.play(Path('unused.wav'), None)
            player.terminate.assert_called_once()

    def test_explicit_preview_without_switching(self):
        self.update(enabled=False)
        self.render.side_effect = lambda text, profile, output, ticket: output.write_bytes(b'preview')
        y.preview('Serena')
        self.assertEqual((self.root/'previews/Serena.wav').read_bytes(), b'preview')
        self.assertFalse(y.read_config()['enabled'])
        self.assertEqual(y.read_config()['default'], '银月')
        with self.assertRaises(ValueError):
            y.preview('../unsafe')

    def test_integration_keeps_unrelated_groups(self):
        path = self.root / 'hooks.json'
        original = {'hooks': {'Stop': [{'matcher':'empty', 'hooks':[]}]}}
        y.write_json(path, original)
        y.integrate('codex')
        self.assertEqual(json.loads(path.read_text())['hooks']['Stop'][1]['hooks'][0]['command'], y.hook_command('codex'))
        y.integrate('codex')
        self.assertEqual(len(list(self.root.glob('*.bak'))), 1)
        y.integrate('codex', True)
        self.assertEqual(json.loads(path.read_text()), original)

    def test_client_choice_follow_default_and_manual_priority(self):
        self.update(client_voices={'codex':'Serena','claude':'Vivian'})
        for client, expected in [('codex','Serena'),('claude','Vivian'),(None,'银月')]:
            y.speak('完成。',client=client)
            self.assertEqual(self.render.call_args.args[1],y.read_config()['voices'][expected])
        y.speak('完成。',voice='银月',client='claude')
        self.assertEqual(self.render.call_args.args[1],y.read_config()['voices']['银月'])
        self.update(default='Vivian',client_voices={'codex':'missing'})
        for client in ('codex','claude'):
            self.assertEqual(y.selected_voice(y.read_config(),client),'Vivian')

    def test_client_config_preserved_when_adding_presets(self):
        self.update(enabled=False, client_voices={'claude':'Serena'})
        y.configure(preset=True)
        self.assertEqual(y.read_config()['client_voices'],{'claude':'Serena'})
        y.speak('完成。',client='claude')
        self.render.assert_not_called()

    def test_install_legacy_upgrade_and_remove(self):
        event = json.dumps({'hook_event_name':'Stop','last_assistant_message':'完成。'})
        self.update(client_voices={'codex':'Serena','claude':'Vivian'})
        with patch.dict(os.environ, {'HOME':str(self.root)}):
            legacy = y.hook_command()
            for agent in ('codex','claude'):
                y.write_json(y.hook_path(agent),{'hooks':{'Stop':[{'hooks':[{'type':'command','command':legacy}]}]}})
            self.assertIsNone(y.legacy_client(legacy))
            y.integrate('codex')
            self.assertEqual(y.legacy_client(legacy),'claude')
            with patch('sys.stdin',io.StringIO(event)),patch('sys.stdout',new_callable=io.StringIO):
                y.run_hook()
            self.assertEqual(self.render.call_args.args[1]['speaker'],'vivian')
            for client, expected in [('codex','serena'),('claude','vivian')]:
                y.integrate(client)
                y.integrate(client)
                groups=json.loads(y.hook_path(client).read_text())['hooks']['Stop']
                self.assertEqual(len(groups),1)
                self.assertEqual(groups[0]['hooks'][0]['command'],legacy+' --client '+client)
                with patch('sys.stdin',io.StringIO(event)),patch('sys.stdout',new_callable=io.StringIO) as out:
                    y.run_hook(client)
                self.assertEqual(json.loads(out.getvalue()),{})
                self.assertEqual(self.render.call_args.args[1]['speaker'],expected)
                y.integrate(client,True)
                self.assertEqual(json.loads(y.hook_path(client).read_text())['hooks']['Stop'],[])

    def test_client_change_while_waiting(self):
        self.update(client_voices={'codex':'Serena','claude':'Vivian'})
        with (self.root/'speech.lock').open('a') as lock:
            fcntl.flock(lock,fcntl.LOCK_EX)
            def change(_):
                self.update(client_voices={'codex':'Vivian','claude':'Serena'})
                fcntl.flock(lock,fcntl.LOCK_UN)
            with patch.object(y.time,'sleep',side_effect=change):
                y.speak('完成。',client='codex')
            self.assertEqual(self.render.call_args.args[1]['speaker'],'vivian')
