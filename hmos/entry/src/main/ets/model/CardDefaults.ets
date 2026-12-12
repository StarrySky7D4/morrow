// Flutter uses this ARGB value for both new ideas and quick captures.
export const defaultCardColor: number = 0xff9d87d4;

// The Core card has an optional Unix millisecond field. Only trust a positive,
// unpadded decimal instant through the end of UTC year 9999.
export function cardCreationMillis(value: string | undefined): number | undefined {
  if (typeof value !== 'string' || !/^[1-9][0-9]{0,14}$/.test(value)) { return undefined; }
  const millis = Number(value);
  return millis <= 253402300799999 ? millis : undefined;
}
