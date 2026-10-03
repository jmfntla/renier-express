import { randomInt } from 'crypto';

/** Guarantee every required class, then shuffle with cryptographic randomness. */
export function generateTemporaryPassword(): string {
  const groups = [
    'abcdefghjkmnpqrstuvwxyz',
    'ABCDEFGHJKMNPQRSTUVWXYZ',
    '23456789',
    '!@#$%&*?',
  ];
  const alphabet = groups.join('');
  const characters = groups.map((group) => group[randomInt(group.length)]);
  while (characters.length < 16) {
    characters.push(alphabet[randomInt(alphabet.length)]);
  }
  for (let i = characters.length - 1; i > 0; i--) {
    const j = randomInt(i + 1);
    [characters[i], characters[j]] = [characters[j], characters[i]];
  }
  return characters.join('');
}
