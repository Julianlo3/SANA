import { createReadStream } from 'node:fs';
import { stat } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  Inject,
  Injectable,
  NotFoundException,
  Optional,
  StreamableFile,
} from '@nestjs/common';
import {
  MANUAL_DESCRIPTORS,
  MANUALS_DIRECTORY,
  type ManualType,
} from './manuals.constants.js';

const DEFAULT_MANUALS_DIR = resolve(
  dirname(fileURLToPath(import.meta.url)),
  '../../assets/manuals',
);

/**
 * Resolves and streams the static PDF manuals bundled with the backend service.
 */
@Injectable()
export class ManualsService {
  private readonly manualsDir: string;

  /**
   * Creates the manuals service.
   *
   * @param manualsDir Optional override directory for locating PDF files.
   */
  constructor(@Optional() @Inject(MANUALS_DIRECTORY) manualsDir?: string) {
    this.manualsDir = manualsDir ?? DEFAULT_MANUALS_DIR;
  }

  /**
   * Opens a streamable PDF download for the requested manual type.
   *
   * @param type Manual identifier (`user` or `technical`).
   * @returns A NestJS StreamableFile configured for PDF attachment download.
   * @throws NotFoundException When the PDF file is missing on disk.
   */
  async getManualStream(type: ManualType): Promise<StreamableFile> {
    const descriptor = MANUAL_DESCRIPTORS[type];
    const filePath = join(this.manualsDir, descriptor.filename);

    let fileSize: number;
    try {
      const fileStats = await stat(filePath);
      if (!fileStats.isFile()) {
        throw new NotFoundException(`Manual "${type}" is not available.`);
      }
      fileSize = fileStats.size;
    } catch (error) {
      if (error instanceof NotFoundException) {
        throw error;
      }
      throw new NotFoundException(`Manual "${type}" is not available.`);
    }

    return new StreamableFile(createReadStream(filePath), {
      type: 'application/pdf',
      disposition: `attachment; filename="${descriptor.downloadFilename}"`,
      length: fileSize,
    });
  }
}
