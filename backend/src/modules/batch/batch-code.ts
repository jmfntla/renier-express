export function batchCodeFor(batch: {
  batchDate: string;
  assignedHub: string;
  clusterLabel: number;
}): string {
  const datePart = batch.batchDate.replace(/-/g, '').slice(0, 8);
  const hubPart = batch.assignedHub === 'makati' ? 'MKT' : 'BUL';
  const seqPart = String(batch.clusterLabel + 1).padStart(2, '0');
  return `RE-${datePart}-${hubPart}-${seqPart}`;
}
