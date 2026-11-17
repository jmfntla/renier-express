/** Rounds a peso amount to whole centavos. */
export function roundMoney(amount: number): number {
  return Math.round(amount * 100) / 100;
}
