/**
 * Types for access-drift.mjs, which stays plain JavaScript so CI can run it
 * through node with no build step.
 */

export interface AccessDrift {
  /** Reviewed, but the decorators now say something else. */
  changed: Array<{ key: string; expected: string; actual: string; source: string }>;
  /** Reviewed, but source no longer declares the route. */
  removed: Array<{ key: string; expected: string; source: string }>;
  /** Declared in source, never reviewed. */
  added: Array<{ key: string; policy: string }>;
  /** Routes in the reviewed matrix. */
  total: number;
  /** Routes found in source. */
  inSource: number;
}

export declare function policiesInSource(): Map<string, string>;
export declare function findDrift(matrix: readonly unknown[]): AccessDrift;
