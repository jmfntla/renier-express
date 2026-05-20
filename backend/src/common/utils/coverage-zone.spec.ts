import {
  isWithinRenierExpressCoverage,
  RENIER_EXPRESS_COVERAGE_MESSAGE,
} from './coverage-zone';

describe('coverage-zone', () => {
  it('accepts coordinates inside supported Renier Express areas', () => {
    expect(isWithinRenierExpressCoverage(14.5547, 121.0244)).toBe(true);
    expect(isWithinRenierExpressCoverage(14.7946, 120.8799)).toBe(true);
    expect(isWithinRenierExpressCoverage(14.3869, 121.0453)).toBe(true);
  });

  it('rejects coordinates outside supported Renier Express areas', () => {
    expect(isWithinRenierExpressCoverage(16.4023, 120.596)).toBe(false);
    expect(isWithinRenierExpressCoverage(10.3157, 123.8854)).toBe(false);
  });

  it('keeps the user-facing rejection message stable', () => {
    expect(RENIER_EXPRESS_COVERAGE_MESSAGE).toContain(
      'not covered by Renier Express',
    );
  });
});
