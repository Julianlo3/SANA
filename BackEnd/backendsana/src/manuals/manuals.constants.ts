/** Supported downloadable manual types exposed by the manuals module. */
export type ManualType = 'user' | 'technical';

/** Static file metadata for a downloadable manual PDF. */
export interface ManualDescriptor {
  /** Exact PDF filename stored inside the manuals assets directory. */
  readonly filename: string;
  /** Suggested filename sent in the Content-Disposition attachment header. */
  readonly downloadFilename: string;
}

/** Optional DI token to override the filesystem directory containing manual PDFs. */
export const MANUALS_DIRECTORY = 'MANUALS_DIRECTORY';

/** Fixed whitelist of downloadable manuals so user input never constructs file paths. */
export const MANUAL_DESCRIPTORS: Readonly<Record<ManualType, ManualDescriptor>> =
  {
    user: {
      filename: 'SANA_Manual_de_Usuario.pdf',
      downloadFilename: 'SANA_Manual_de_Usuario.pdf',
    },
    technical: {
      filename: 'SANA_Manual_Tecnico.pdf',
      downloadFilename: 'SANA_Manual_Tecnico.pdf',
    },
  };
