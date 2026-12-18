import importlib.util
import json
from pathlib import Path
import tempfile
import subprocess
import sys
import unittest

spec = importlib.util.spec_from_file_location('publisher', Path(__file__).resolve().parents[1] / 'Scripts/publish-learning-videos.py')
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)


class LearningVideoPublisherTests(unittest.TestCase):
    def test_explicit_manifest_ignores_growing_default(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory)
            (source / 'manifest.json').write_text('unrelated growing catalog: must not be read')
            manifest = {'exam': 'ITパスポート', 'topics': [{
                'id': 'one', 'title': '追加テーマ', 'category': 'テクノロジ系',
                'main': {'file': 'one.mp4', 'seconds': 1}, 'shorts': []}]}
            frozen = json.dumps(manifest, ensure_ascii=False).encode()
            (source / 'manifest_v1.json').write_bytes(frozen)
            (source / 'one.mp4').write_bytes(b'original video fixture')
            self.assertEqual(publisher.validate(source, source / 'manifest_v1.json'), (frozen, ['one.mp4']))
            # The publisher rejects missing media before any upload starts.
            (source / 'one.mp4').unlink()
            with self.assertRaisesRegex(AssertionError, 'Missing one.mp4'):
                publisher.validate(source, source / 'manifest_v1.json')

    def test_cli_requires_an_explicit_catalog_before_any_network_access(self):
        result = subprocess.run([sys.executable, str(Path(publisher.__file__)), '/missing/video/folder', '--upload'], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)
        self.assertIn('--manifest', result.stderr)

    def test_55_theme_fixture(self):
        manifest = Path(__file__).parent / 'Fixtures/learning-videos-manifest.json'
        catalog = json.loads(manifest.read_bytes())
        self.assertEqual(len(catalog['topics']), 55)
        self.assertTrue(all(len(topic['shorts']) == 3 for topic in catalog['topics']))
        files = [clip['file'] for topic in catalog['topics'] for clip in [topic['main'], *topic['shorts']]]
        self.assertEqual(len(set(files)), 220)


if __name__ == '__main__':
    unittest.main()
