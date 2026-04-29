// Minimal local shim for `Express.Multer.File`. The runtime type comes from
// `multer` (already a dependency); we avoid pulling in `@types/multer` just
// for this single interface.
declare global {
  namespace Express {
    namespace Multer {
      interface File {
        fieldname: string;
        originalname: string;
        encoding: string;
        mimetype: string;
        size: number;
        buffer: Buffer;
        destination?: string;
        filename?: string;
        path?: string;
      }
    }
  }
}

export {};
