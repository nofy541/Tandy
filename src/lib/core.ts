import { Unzip, UnzipInflate } from 'fflate';

export type Design = { name: string; background: string; color: string; style: 'system' | 'anime' | 'none'; seconds: boolean; scale: number; position: number; image: string | null };
export const initialDesign: Design = { name: 'Мои обои', background: '#142C48', color: '#FFFFFF', style: 'system', seconds: true, scale: 1, position: 0.18, image: null };
export function parseDesign(text: string): Design {
  const project = JSON.parse(text);
  if (project.format !== 'tandy' || project.version !== 1) throw new Error('Это не проект Tandy версии 1.');
  const design = project.design as Design;
  if (!design || typeof design.name !== 'string' || design.name.length > 80 || !/^#[\da-f]{6}$/i.test(design.background) || !/^#[\da-f]{6}$/i.test(design.color) || !['system', 'anime', 'none'].includes(design.style) || typeof design.seconds !== 'boolean' || !Number.isFinite(design.scale) || design.scale < 0.5 || design.scale > 1.4 || !Number.isFinite(design.position) || design.position < 0.1 || design.position > 0.65 || (design.image !== null && (typeof design.image !== 'string' || !/^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(design.image) || design.image.length > 12_000_000))) throw new Error('Некорректные настройки проекта.');
  return { name: design.name, background: design.background, color: design.color, style: design.style, seconds: design.seconds, scale: design.scale, position: design.position, image: design.image };
}
export const serializeDesign = (design: Design) => JSON.stringify({ format: 'tandy', version: 1, design }, null, 2);
export const formatTime = (date: Date, seconds: boolean) => [date.getHours(), date.getMinutes(), ...(seconds ? [date.getSeconds()] : [])].map(value => String(value).padStart(2, '0')).join(':');
export function trustedUrl(value: string) {
  try { const parsed = new URL(value); return parsed.protocol === 'https:' && ['raw.githubusercontent.com', 'atums.world'].includes(parsed.hostname) && !parsed.username && !parsed.password; } catch { return false; }
}
export type ArchiveImage = { path: string; uri: string };
export type ArchiveInfo = { name: string; entries: number; scripts: number; images: ArchiveImage[]; warnings: string[] };
function encodeBase64(bytes: Uint8Array) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  let result = '';
  for (let offset = 0; offset < bytes.length; offset += 3) {
    const first = bytes[offset]!; const second = bytes[offset + 1] ?? 0; const third = bytes[offset + 2] ?? 0;
    result += alphabet[first >> 2]! + alphabet[((first & 3) << 4) | (second >> 4)]! + (offset + 1 < bytes.length ? alphabet[((second & 15) << 2) | (third >> 6)]! : '=') + (offset + 2 < bytes.length ? alphabet[third & 63]! : '=');
  }
  return result;
}
export function imageDataUri(bytes: Uint8Array): string {
  let mime: string;
  if (bytes[0] === 137 && bytes[1] === 80 && bytes[2] === 78 && bytes[3] === 71) mime = 'png';
  else if (bytes[0] === 255 && bytes[1] === 216 && bytes[2] === 255) mime = 'jpeg';
  else if (String.fromCharCode(...bytes.slice(0, 6)).match(/^GIF8[79]a$/)) mime = 'gif';
  else if (String.fromCharCode(...bytes.slice(0, 4)) === 'RIFF' && String.fromCharCode(...bytes.slice(8, 12)) === 'WEBP') mime = 'webp';
  else throw new Error('Поддерживаются только PNG, JPEG, GIF и WebP.');
  return `data:image/${mime};base64,${encodeBase64(bytes)}`;
}
export function inspectArchive(bytes: Uint8Array, name: string): ArchiveInfo {
  if (bytes.length > 64 * 1024 * 1024) throw new Error('Архив больше 64 МБ.');
  if (bytes.length < 22) throw new Error('Повреждённый ZIP-архив.');
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let end = bytes.length - 22;
  while (end >= Math.max(0, bytes.length - 65557) && view.getUint32(end, true) !== 0x06054b50) end--;
  if (end < 0 || view.getUint32(end, true) !== 0x06054b50) throw new Error('Файл не является ZIP-пакетом .tendies.');
  const count = view.getUint16(end + 10, true); let offset = view.getUint32(end + 16, true);
  if (count > 3000 || view.getUint16(end + 4, true) !== 0 || view.getUint16(end + 6, true) !== 0 || offset >= end) throw new Error('Многотомный, ZIP64 или слишком большой архив не поддерживается.');
  let total = 0; let scripts = 0; const names = new Set<string>(); const candidates = new Set<string>();
  const decoder = new TextDecoder();
  for (let index = 0; index < count; index++) {
    if (offset + 46 > end || view.getUint32(offset, true) !== 0x02014b50) throw new Error('Повреждённый каталог ZIP.');
    const compressed = view.getUint32(offset + 20, true); const expanded = view.getUint32(offset + 24, true);
    const length = view.getUint16(offset + 28, true); const extra = view.getUint16(offset + 30, true); const comment = view.getUint16(offset + 32, true);
    if (offset + 46 + length + extra + comment > end) throw new Error('Повреждённое имя файла ZIP.');
    const path = decoder.decode(bytes.slice(offset + 46, offset + 46 + length));
    if (path.length > 600 || path.includes('\\') || path.includes('\0') || /(^\/|^[A-Za-z]:|(^|\/)\.\.(\/|$))/.test(path) || names.has(path) || view.getUint16(offset + 8, true) & 1 || expanded === 0xffffffff || compressed === 0xffffffff) throw new Error('Небезопасный путь, дубль или зашифрованный файл в ZIP.');
    names.add(path); total += expanded;
    if (total > 160 * 1024 * 1024 || expanded / Math.max(compressed, 1) > 250) throw new Error('Слишком большой объём распаковки.');
    if (/\.(js|caml)$/i.test(path)) scripts++;
    if (candidates.size < 32 && expanded < 8 * 1024 * 1024 && /\.(png|jpe?g|gif|webp)$/i.test(path) && !path.includes('__MACOSX')) candidates.add(path);
    offset += 46 + length + extra + comment;
  }
  const images: ArchiveImage[] = []; let decodedBytes = 0;
  const unzip = new Unzip(file => {
    if (!candidates.has(file.name)) return;
    const chunks: Uint8Array[] = []; let size = 0;
    file.ondata = (error, data, final) => {
      if (error) throw new Error('Ошибка распаковки изображения.');
      size += data.length; decodedBytes += data.length;
      if (size > 8 * 1024 * 1024 || decodedBytes > 40 * 1024 * 1024) { file.terminate(); throw new Error('Превышен лимит предпросмотра.'); }
      chunks.push(data);
      if (final) { const result = new Uint8Array(size); let cursor = 0; for (const chunk of chunks) { result.set(chunk, cursor); cursor += chunk.length; } try { images.push({ path: file.name, uri: imageDataUri(result) }); } catch {} }
    };
    file.start();
  });
  unzip.register(UnzipInflate);
  for (let position = 0; position < bytes.length; position += 1024) unzip.push(bytes.subarray(position, position + 1024), position + 1024 >= bytes.length);
  return { name, entries: count, scripts, images, warnings: ['Это просмотр ресурсов, а не воспроизведение Core Animation iOS.', ...(scripts ? ['Сценарии и CAML не выполнялись.'] : []), ...(candidates.size === 32 ? ['Показаны первые 32 изображения.'] : [])] };
}
