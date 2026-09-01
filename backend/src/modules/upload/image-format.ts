/**
 * Identifies an image from its bytes rather than its declared MIME type.
 *
 * `file.mimetype` is copied straight from the client's multipart header, so
 * validating against it only checks that the uploader was willing to type
 * "image/jpeg" — any content at all passed as long as the label was right.
 */
export type SniffedImageFormat = 'jpeg' | 'png' | 'unknown';

export function sniffImageFormat(buffer: Buffer): SniffedImageFormat {
  if (
    buffer.length >= 3 &&
    buffer[0] === 0xff &&
    buffer[1] === 0xd8 &&
    buffer[2] === 0xff
  ) {
    return 'jpeg';
  }

  const pngSignature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (
    buffer.length >= pngSignature.length &&
    pngSignature.every((byte, index) => buffer[index] === byte)
  ) {
    return 'png';
  }

  return 'unknown';
}
