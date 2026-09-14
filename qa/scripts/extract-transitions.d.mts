/**
 * Types for extract-transitions.mjs, which stays plain JavaScript so it can be
 * run through node with no build step - the same arrangement as
 * access-drift.d.mts.
 */

/** Current status -> the statuses the backend permits it to move to. */
export type TransitionTable = Record<string, string[]>;

export declare function statusesInSource(): string[];
export declare function transitionsInSource(): TransitionTable;
