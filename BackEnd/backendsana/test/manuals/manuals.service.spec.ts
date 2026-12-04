import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { NotFoundException, StreamableFile } from '@nestjs/common';
import { describe, expect, it } from 'vitest';
import { ManualsService } from '../../src/manuals/manuals.service.js';

async function readFirstBytes(
  file: StreamableFile,
  count: number,
): Promise<Buffer> {
  const stream = file.getStream();
  return new Promise<Buffer>((resolve, reject) => {
    const chunks: Buffer[] = [];
    let total = 0;

    stream.on('data', (chunk: Buffer | string) => {
      const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
      chunks.push(buffer);
      total += buffer.length;
      if (total >= count) {
        stream.destroy();
        resolve(Buffer.concat(chunks).subarray(0, count));
      }
    });
    stream.on('end', () => {
      resolve(Buffer.concat(chunks).subarray(0, count));
    });
    stream.on('error', reject);
  });
}

describe('ManualsService', () => {
  const service = new ManualsService();

  it('streams the bundled SANA user manual PDF with attachment headers', async () => {
    const file = await service.getManualStream('user');
    const headers = file.getHeaders();

    expect(file).toBeInstanceOf(StreamableFile);
    expect(headers.type).toBe('application/pdf');
    expect(headers.disposition).toBe(
      'attachment; filename="SANA_Manual_de_Usuario.pdf"',
    );
    expect(Number(headers.length)).toBeGreaterThan(0);

    const signature = await readFirstBytes(file, 5);
    expect(signature.toString('ascii')).toBe('%PDF-');
  });

  it('streams the bundled SANA technical manual PDF with attachment headers', async () => {
    const file = await service.getManualStream('technical');
    const headers = file.getHeaders();

    expect(file).toBeInstanceOf(StreamableFile);
    expect(headers.type).toBe('application/pdf');
    expect(headers.disposition).toBe(
      'attachment; filename="SANA_Manual_Tecnico.pdf"',
    );
    expect(Number(headers.length)).toBeGreaterThan(0);

    const signature = await readFirstBytes(file, 5);
    expect(signature.toString('ascii')).toBe('%PDF-');
  });

  it('throws NotFoundException when the manual file does not exist', async () => {
    const emptyDir = await mkdtemp(join(tmpdir(), 'sana-manuals-empty-'));
    try {
      const missingService = new ManualsService(emptyDir);
      await expect(missingService.getManualStream('user')).rejects.toThrow(
        NotFoundException,
      );
      await expect(missingService.getManualStream('technical')).rejects.toThrow(
        NotFoundException,
      );
    } finally {
      await rm(emptyDir, { recursive: true, force: true });
    }
  });
});
