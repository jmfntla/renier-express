/**
 * Lets a service make a sequence of repository writes atomic without knowing
 * which persistence mode is active.
 *
 * Before this existed, `createBooking` wrote an order, two stops, a status
 * transition and a training row as five independent statements — a failure
 * partway through left an order with no stops, invisible to routing and
 * unbatchable forever.
 */
export abstract class UnitOfWork {
  /**
   * Runs `fn` atomically. Nesting joins the outer unit rather than opening a
   * second one, so a transactional method stays correct when called from
   * another transactional method.
   */
  abstract run<T>(fn: () => Promise<T>): Promise<T>;

  /**
   * Serializes concurrent work on a logical key for the rest of the unit.
   * For check-then-act sequences — daily capacity, reference numbering — that
   * no database constraint can express. Must be called inside `run`.
   */
  abstract lock(key: string): Promise<void>;
}
