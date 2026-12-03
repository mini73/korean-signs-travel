"""Offline boundary tests; no downloads, source edits or user stores."""
import importlib.util, os, subprocess, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
SCRIPT=Path(__file__).with_name('collect-commons.py')
spec=importlib.util.spec_from_file_location('collector',SCRIPT);collector=importlib.util.module_from_spec(spec);spec.loader.exec_module(collector)
class CollectionTests(unittest.TestCase):
 def test_license_allowlist_excludes_noncommercial_and_no_derivatives(self):
  for value in ['CC BY-SA 3.0','CC BY 4.0','CC0']:self.assertTrue(collector.license_allowed(value))
  for value in ['CC BY-NC 4.0','CC BY-ND 4.0','unknown','CC BY 4.0 extra']:self.assertFalse(collector.license_allowed(value))
 def test_untrusted_urls_never_open(self):
  with patch.object(collector,'urlopen') as call:
   for url in ['http://commons.wikimedia.org/a','https://evil.test/a','file:///tmp/a']:
    with self.assertRaises(ValueError):collector.get(url)
   call.assert_not_called()
 def test_oversize_response_rejected_before_save(self):
  class Response:
   url='https://upload.wikimedia.org/a'
   def __enter__(self):return self
   def __exit__(self,*args):pass
   def read(self,n):return b'x'*n
  with patch.object(collector,'urlopen',return_value=Response()):
   with self.assertRaisesRegex(ValueError,'size limit'):collector.get(Response.url,16)
 def test_existing_original_preserved(self):
  with tempfile.TemporaryDirectory() as directory:
   p=Path(directory)/'original.jpg';collector.save(p,b'original');collector.save(p,b'original')
   with self.assertRaisesRegex(ValueError,'refuse overwrite'):collector.save(p,b'changed')
   self.assertEqual(p.read_bytes(),b'original')
 def test_debug_bundle_removed_from_release_product_only(self):
  with tempfile.TemporaryDirectory() as directory:
   root=Path(directory);source=root/'content/candidates/app-development';source.mkdir(parents=True);(source/'manifest.json').write_text('{"testOnly":true}')
   (root/'ios').mkdir();product=root/'build';product.mkdir()
   env=dict(os.environ,TARGET_BUILD_DIR=str(product),UNLOCALIZED_RESOURCES_FOLDER_PATH='App.app',SRCROOT=str(root/'ios'),CONFIGURATION='Debug')
   script=str(SCRIPT.with_name('bundle-development.sh'))
   subprocess.run(['/bin/sh',script],env=env,check=True)
   self.assertTrue((product/'App.app/DevelopmentContent/manifest.json').exists())
   env['CONFIGURATION']='Release';subprocess.run(['/bin/sh',script],env=env,check=True)
   self.assertFalse((product/'App.app/DevelopmentContent').exists());self.assertTrue((source/'manifest.json').exists())
   env['UNLOCALIZED_RESOURCES_FOLDER_PATH']='../escape'
   self.assertNotEqual(subprocess.run(['/bin/sh',script],env=env).returncode,0)
 def test_reassembly_preserves_unapproved_audio_and_rejects_tampering(self):
  import hashlib
  spec=importlib.util.spec_from_file_location('assembly',SCRIPT.with_name('assemble-development.py'));a=importlib.util.module_from_spec(spec);spec.loader.exec_module(a)
  with tempfile.TemporaryDirectory() as directory:
   root=Path(directory);(root/'audio.wav').write_bytes(b'fixture')
   sign=dict(korean='약국',sourceVersion=1)
   audio=dict(path='audio.wav',sha256=hashlib.sha256(b'fixture').hexdigest(),text='약국',sourceVersion=1,language='kor',reviewed=False,approved=False)
   a.preserve_audio(sign,dict(pronunciation=audio),root);self.assertEqual(sign['pronunciation'],audio)
   changed=dict(korean='은행',sourceVersion=2);a.preserve_audio(changed,dict(pronunciation=audio),root);self.assertNotIn('pronunciation',changed)
   (root/'audio.wav').write_bytes(b'tampered')
   with self.assertRaises(AssertionError):a.preserve_audio(sign,dict(pronunciation=audio),root)
if __name__=='__main__':unittest.main()
