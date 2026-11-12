import {
  ArgumentsHost,
  Catch,
  ExceptionFilter,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';

const GENERIC_SERVER_MESSAGE =
  'Something went wrong on our end. Please try again in a moment.';

/**
 * Response body for a 5xx whose fixed message is meant for the user, such as
 * "the archive key is not set up". Other 5xx messages are replaced with the
 * generic one because they may carry database or config detail.
 */
export function exposedServerError(message: string) {
  return { message, exposeMessage: true };
}

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger(HttpExceptionFilter.name);

  catch(exception: unknown, host: ArgumentsHost): void {
    const context = host.switchToHttp();
    const response = context.getResponse();
    const request = context.getRequest();

    const status =
      exception instanceof HttpException
        ? exception.getStatus()
        : HttpStatus.INTERNAL_SERVER_ERROR;

    // The raw, developer-facing detail. For HttpExceptions this is whatever the
    // thrower passed; for anything else it is the underlying error message/stack.
    const rawResponse =
      exception instanceof HttpException
        ? exception.getResponse()
        : { message: 'Internal server error' };

    const developerMessage = this.extractDeveloperMessage(exception, rawResponse);

    // Server errors (>= 500) must never leak internal detail (database errors,
    // stack traces, config messages) to the client. We keep the raw detail in the
    // logs and in `developerMessage` (only surfaced when the app is in developer
    // mode) while showing a generic, friendly `message` to real users.
    const isServerError = status >= HttpStatus.INTERNAL_SERVER_ERROR;

    if (isServerError) {
      this.logger.error(
        `${request.method} ${request.url} -> ${status}: ${developerMessage}`,
        exception instanceof Error ? exception.stack : undefined,
      );
    }

    const baseError: Record<string, unknown> =
      typeof rawResponse === 'object' && rawResponse !== null
        ? { ...(rawResponse as Record<string, unknown>) }
        : {};
    // Opt-in for a server error whose message was written for the user and
    // carries no internal detail (see exposedServerError). Never set from
    // anything derived from a caught error.
    const exposeMessage =
      exception instanceof HttpException && baseError.exposeMessage === true;
    delete baseError.exposeMessage;

    const userMessage =
      isServerError && !exposeMessage
        ? GENERIC_SERVER_MESSAGE
        : (this.extractUserMessage(rawResponse) ?? GENERIC_SERVER_MESSAGE);

    // Only expose the raw developer-facing detail outside production, or when a
    // trusted DEVELOPER_MODE flag is set. In production the detail stays in the
    // server logs so internal database/config messages are never returned to
    // clients hitting the API directly.
    const exposeDeveloperDetail =
      process.env.NODE_ENV !== 'production' ||
      (process.env.DEVELOPER_MODE ?? '').trim().toLowerCase() === 'true';

    response.status(status).json({
      success: false,
      statusCode: status,
      path: request.url,
      error: {
        ...baseError,
        message: userMessage,
        ...(exposeDeveloperDetail ? { developerMessage } : {}),
      },
      timestamp: new Date().toISOString(),
    });
  }

  private extractUserMessage(rawResponse: unknown): string | undefined {
    if (typeof rawResponse === 'string') {
      return rawResponse;
    }
    if (typeof rawResponse === 'object' && rawResponse !== null) {
      const message = (rawResponse as Record<string, unknown>).message;
      if (typeof message === 'string' && message.trim().length > 0) {
        return message;
      }
      if (Array.isArray(message) && message.length > 0) {
        return message.join(', ');
      }
    }
    return undefined;
  }

  private extractDeveloperMessage(
    exception: unknown,
    rawResponse: unknown,
  ): string {
    const fromResponse = this.extractUserMessage(rawResponse);
    if (fromResponse) {
      return fromResponse;
    }
    if (exception instanceof Error && exception.message) {
      return exception.message;
    }
    return 'Internal server error';
  }
}
