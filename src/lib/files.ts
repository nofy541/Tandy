import { Platform } from 'react-native';
import * as DocumentPicker from 'expo-document-picker';
import { imageDataUri, trustedUrl } from './core';

export async function pickFile(limit = 64 * 1024 * 1024) {
  const result = await DocumentPicker.getDocumentAsync({ type: '*/*', copyToCacheDirectory: true, multiple: false, base64: false });
  if (result.canceled) return null;
  const asset = result.assets[0]!;
  if (asset.size && asset.size > limit) throw new Error('Файл превышает допустимый размер.');
  let bytes: Uint8Array;
  if (Platform.OS === 'web' && asset.file) bytes = new Uint8Array(await asset.file.arrayBuffer());
  else { const { File } = await import('expo-file-system'); const file = new File(asset.uri); if (file.size > limit) throw new Error('Файл слишком большой.'); bytes = await file.bytes(); }
  if (bytes.length > limit) throw new Error('Файл слишком большой.');
  return { name: asset.name, bytes };
}
export async function pickImage() { const file = await pickFile(8 * 1024 * 1024); return file ? imageDataUri(file.bytes) : null; }
export async function shareFile(name: string, bytes: Uint8Array, mime = 'application/octet-stream') {
  const safeName = name.replace(/[^\p{L}\p{N}_. -]/gu, '_').slice(0, 100);
  if (Platform.OS === 'web') {
    const blob = new Blob([new Uint8Array(bytes).buffer], { type: mime }); const url = URL.createObjectURL(blob);
    const anchor = document.createElement('a'); anchor.href = url; anchor.download = safeName; anchor.click(); setTimeout(() => URL.revokeObjectURL(url), 10000);
  } else {
    const { File, Paths } = await import('expo-file-system'); const sharing = await import('expo-sharing');
    if (!await sharing.isAvailableAsync()) throw new Error('Системное меню экспорта недоступно.');
    const file = new File(Paths.cache, safeName); file.create({ overwrite: true }); file.write(bytes);
    await sharing.shareAsync(file.uri, { mimeType: mime, UTI: 'public.data' });
  }
}
export async function downloadPackage(url: string, name: string) {
  if (!trustedUrl(url) || !/\.(tendies|batter)$/i.test(new URL(url).pathname)) throw new Error('Источник пакета не разрешён.');
  const response = await fetch(url);
  if (!response.ok) throw new Error('Не удалось скачать пакет.');
  if (Number(response.headers.get('content-length')) > 64 * 1024 * 1024) throw new Error('Пакет больше 64 МБ.');
  const bytes = new Uint8Array(await response.arrayBuffer()); if (bytes.length > 64 * 1024 * 1024) throw new Error('Пакет больше 64 МБ.');
  await shareFile(name, bytes);
}
