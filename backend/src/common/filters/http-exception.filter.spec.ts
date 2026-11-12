import {
  ArgumentsHost,
  BadRequestException,
  InternalServerErrorException,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import {
  exposedServerError,
  HttpExceptionFilter,
} from './http-exception.filter';

const GENERIC =
  'Something went wrong on our end. Please try again in a moment.';

function respond(exception: unknown) {
  let body: Record<string, any> = {};
  let status = 0;
  const response = {
    status: (code: number) => {
      status = code;
      return response;
    },
    json: (value: Record<string, any>) => {
      body = value;
    },
  };
  const host = {
    switchToHttp: () => ({
      getResponse: () => response,
      getRequest: () => ({ method: 'POST', url: '/x' }),
    }),
  } as unknown as ArgumentsHost;
  new HttpExceptionFilter().catch(exception, host);
  return { status, error: body.error as Record<string, unknown> };
}

describe('HttpExceptionFilter', () => {
  beforeEach(() => {
    jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
  });
  afterEach(() => jest.restoreAllMocks());

  it('replaces an ordinary server error message with the generic one', () => {
    for (const exception of [
      new InternalServerErrorException('relation "x" does not exist'),
      new ServiceUnavailableException('S3 bucket misconfigured'),
      new Error('boom'),
    ]) {
      expect(respond(exception).error.message).toBe(GENERIC);
    }
  });

  it('keeps an opted-in server error message and drops the flag', () => {
    const { status, error } = respond(
      new ServiceUnavailableException(exposedServerError('Key is not set up.')),
    );
    expect(status).toBe(503);
    expect(error.message).toBe('Key is not set up.');
    expect(error).not.toHaveProperty('exposeMessage');
  });

  it('leaves client errors unchanged', () => {
    expect(respond(new BadRequestException('Bad reason.')).error.message).toBe(
      'Bad reason.',
    );
  });
});
