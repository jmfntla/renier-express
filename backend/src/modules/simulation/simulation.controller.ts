import {
  BadRequestException,
  Body,
  Controller,
  Get,
  NotFoundException,
  Param,
  Post,
  Req,
  Res,
  UseGuards,
} from '@nestjs/common';
import { ApiExcludeEndpoint, ApiOperation, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';
import { join } from 'path';
import { ConfigService } from '@nestjs/config';
import { ClockService } from '../../common/clock/clock.service';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { philippineDateKey } from '../../common/utils/philippine-time';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { Profile } from '../../store/types';
import {
  AdvanceClockDto,
  RollbackRestorePointDto,
  SetClockDto,
  StartRestorePointDto,
  StartRunDto,
  TeardownDto,
} from './dto/simulation.dto';
import { RestorePointService } from './restore-point.service';
import { SEED_EMAIL_DOMAIN, ScenarioRunner } from './scenario.runner';

/**
 * Serves the control panel itself. Unauthenticated because the page has to
 * render before anyone can log in; it contains no data, only the shell that
 * then calls the guarded endpoints below with an admin token.
 */
@Controller('simulation')
export class SimulationUiController {
  @Get()
  @ApiExcludeEndpoint()
  panel(@Res() response: Response) {
    response.sendFile(join(__dirname, 'public', 'index.html'));
  }

  /**
   * The panel's behaviour, served as a same-origin file.
   *
   * It cannot be an inline <script>: helmet sets `script-src 'self'`, which
   * blocks inline execution outright. The page still rendered, so the bug
   * looked like nothing at all until a button did nothing.
   */
  @Get('app.js')
  @ApiExcludeEndpoint()
  panelScript(@Res() response: Response) {
    response.type('application/javascript');
    response.sendFile(join(__dirname, 'public', 'app.js'));
  }
}

@ApiTags('Simulation')
@Controller('simulation')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class SimulationController {
  constructor(
    private readonly clock: ClockService,
    private readonly configService: ConfigService,
    private readonly runner: ScenarioRunner,
    private readonly restorePoints: RestorePointService,
    private readonly orders: OrderRepository,
    private readonly batches: BatchRepository,
    private readonly profiles: ProfileRepository,
    private readonly riderProfiles: RiderProfileRepository,
  ) {}

  private actorLabel(user: Profile): string {
    return `${user.fullName} <${user.email}>`;
  }

  @Get('clock')
  @ApiOperation({ summary: 'Current real and simulated time' })
  getClock() {
    return this.clock.state();
  }

  @Post('clock/advance')
  @ApiOperation({
    summary: 'Move the simulated clock and run catch-up work',
    description:
      'Jumping past an interval boundary would otherwise skip every sweep ' +
      'the jump covered, leaving expired intra-day requests pending forever.',
  })
  async advance(
    @Req() request: { user: Profile },
    @Body() dto: AdvanceClockDto,
  ) {
    const deltaMs =
      (dto.days ?? 0) * 86_400_000 +
      (dto.hours ?? 0) * 3_600_000 +
      (dto.minutes ?? 0) * 60_000;
    if (deltaMs === 0) {
      throw new BadRequestException(
        'Provide days, hours or minutes to advance',
      );
    }
    this.clock.advanceMs(deltaMs, this.actorLabel(request.user));
    const caughtUp = await this.clock.runAdvanceHandlers();
    return { ...this.clock.state(), caughtUp };
  }

  @Post('clock/set')
  @ApiOperation({ summary: 'Jump the simulated clock to an absolute instant' })
  async setClock(@Req() request: { user: Profile }, @Body() dto: SetClockDto) {
    this.clock.setTo(new Date(dto.target), this.actorLabel(request.user));
    const caughtUp = await this.clock.runAdvanceHandlers();
    return { ...this.clock.state(), caughtUp };
  }

  @Post('clock/reset')
  @ApiOperation({ summary: 'Return the simulated clock to real time' })
  async resetClock(@Req() request: { user: Profile }) {
    this.clock.reset(this.actorLabel(request.user));
    const caughtUp = await this.clock.runAdvanceHandlers();
    return { ...this.clock.state(), caughtUp };
  }

  @Post('tick')
  @ApiOperation({ summary: 'Run catch-up work without moving the clock' })
  async tick() {
    return { caughtUp: await this.clock.runAdvanceHandlers() };
  }

  @Post('runs')
  @ApiOperation({
    summary: 'Start a seeding run in the background',
    description:
      'With `visibility: "live"` the rows are written untagged so the admin ' +
      'app can see them, which also means teardown-by-tag cannot remove ' +
      'them — so that mode requires an open restore point to undo it.',
  })
  async startRun(@Body() dto: StartRunDto) {
    if (dto.visibility === 'live' && !dto.dryRun) {
      const open = await this.restorePoints.open();
      if (!open) {
        throw new BadRequestException(
          'Live mode writes untagged rows, which teardown-by-tag will not ' +
            'match. Open a restore point first so the run can be rolled ' +
            'back, or use the default tagged mode.',
        );
      }
    }
    return this.runner.start(dto);
  }

  @Get('runs')
  @ApiOperation({ summary: 'List runs from this process' })
  listRuns() {
    return this.runner.listRuns().map(({ events, ...rest }) => ({
      ...rest,
      eventCount: events.length,
    }));
  }

  @Get('runs/:id')
  @ApiOperation({ summary: 'Run detail including its event log' })
  getRun(@Param('id') id: string) {
    const run = this.runner.getRun(id);
    if (!run) {
      throw new NotFoundException('Run not found');
    }
    return run;
  }

  @Post('teardown')
  @ApiOperation({
    summary: 'Delete every row carrying a run tag',
    description:
      'Scoped delete in foreign-key order inside one transaction. Never ' +
      'truncates and never touches an untagged row.',
  })
  async teardown(@Body() dto: TeardownDto) {
    if (dto.tag !== dto.confirmTag) {
      throw new BadRequestException('tag and confirmTag must match');
    }
    const counts = await this.runner.teardown(dto.tag);
    const total = Object.values(counts).reduce((sum, n) => sum + n, 0);
    return { tag: dto.tag, total, counts };
  }

  // ----------------------------------------------------------- restore points

  @Get('restore-points')
  @ApiOperation({
    summary: 'Restore points, newest first',
    description:
      'The open one — at most one at a time — carries a live count of the ' +
      'row changes journalled so far.',
  })
  listRestorePoints() {
    return this.restorePoints.list();
  }

  @Post('restore-points')
  @ApiOperation({
    summary: 'Open a restore point — the start of a simulation',
    description:
      'From here until it is rolled back or released, the previous contents ' +
      'of every changed row are journalled, whoever makes the change. That ' +
      'includes work done by hand through the admin app or a rider handset, ' +
      'which is exactly what teardown-by-tag cannot undo.',
  })
  startRestorePoint(
    @Req() request: { user: Profile },
    @Body() dto: StartRestorePointDto,
  ) {
    return this.restorePoints.start(dto.label, this.actorLabel(request.user));
  }

  @Post('restore-points/:id/rollback')
  @ApiOperation({
    summary: 'Roll back to a restore point — the end of a simulation',
    description:
      'Replays the journal backwards: inserts are deleted, updates and ' +
      'deletes are restored from their previous contents. One transaction, ' +
      'no TRUNCATE, and a row that was not changed inside the window is ' +
      'never touched.',
  })
  async rollbackRestorePoint(
    @Req() request: { user: Profile },
    @Param('id') id: string,
    @Body() dto: RollbackRestorePointDto,
  ) {
    const { point, result } = await this.restorePoints.rollback(
      id,
      dto.confirmLabel,
      this.actorLabel(request.user),
    );
    return { restorePoint: point, ...result };
  }

  @Post('restore-points/:id/release')
  @ApiOperation({
    summary: 'Close a restore point and keep the changes',
    description:
      'Discards the journal without applying it. For when the simulation ' +
      'produced something worth keeping.',
  })
  async releaseRestorePoint(
    @Req() request: { user: Profile },
    @Param('id') id: string,
  ) {
    const { point, discarded } = await this.restorePoints.release(
      id,
      this.actorLabel(request.user),
    );
    return { restorePoint: point, discarded };
  }

  @Get('state')
  @ApiOperation({ summary: 'Read-only snapshot for the control panel' })
  async state() {
    const simulatedToday = philippineDateKey(this.clock.now());
    const [allOrders, todayBatches, riders, pending, restorePoint] =
      await Promise.all([
        this.orders.list(),
        this.batches.listForDate(simulatedToday),
        this.riderProfiles.list(),
        this.profiles.listByRegistrationStatus('pending'),
        this.restorePoints.open(),
      ]);

    const byStatus: Record<string, number> = {};
    const byTag: Record<string, number> = {};
    for (const order of allOrders) {
      byStatus[order.currentStatus] = (byStatus[order.currentStatus] ?? 0) + 1;
      const tag = order.testRunId ?? '(untagged)';
      byTag[tag] = (byTag[tag] ?? 0) + 1;
    }

    const riderRows = await Promise.all(
      riders.map(async (rider) => {
        const profile = await this.profiles.getById(rider.profileId);
        return {
          id: rider.id,
          name: profile?.fullName ?? 'unknown',
          email: profile?.email ?? '',
          coverageZone: rider.coverageZone,
          isAvailable: rider.isAvailable,
          batchesToday: todayBatches.filter(
            (b) => b.assignedRiderId === rider.id,
          ).length,
        };
      }),
    );

    return {
      clock: this.clock.state(),
      // Surfaced so the panel's danger rail always names the database being
      // written to. Host only — never the credentials in DATABASE_URL.
      persistence: resolvePersistenceMode(this.configService),
      databaseHost: databaseHost(
        this.configService.get<string>('DATABASE_URL'),
      ),
      simulatedToday,
      restorePoint: restorePoint ?? null,
      orders: {
        total: allOrders.length,
        byStatus,
        byTag,
        // Counted separately because this is the number that makes a seeding
        // run look like it failed: these rows exist, but every ordinary
        // caller — the admin app, Swagger, the reports — is scoped to
        // `test_run_id IS NULL` and cannot see any of them.
        hiddenByTag: allOrders.filter((order) => !!order.testRunId).length,
      },
      batchesToday: todayBatches.length,
      pendingApprovals: pending.length,
      riders: riderRows,
    };
  }

  @Get('actors')
  @ApiOperation({ summary: 'Seeded accounts and their credentials' })
  async actors() {
    const all = await this.profiles.list();
    return all
      .filter((profile) => profile.email.endsWith(`@${SEED_EMAIL_DOMAIN}`))
      .map((profile) => ({
        role: profile.role,
        name: profile.fullName,
        email: profile.email,
        password: 'SeedPass123!',
        registrationStatus: profile.registrationStatus,
        testRunId: profile.testRunId,
      }));
  }
}

/** Host portion of a connection string, or a safe placeholder. */
function databaseHost(connectionString?: string): string {
  if (!connectionString) {
    return 'none';
  }
  try {
    return new URL(connectionString).hostname || 'unknown';
  } catch {
    return 'unparseable';
  }
}
