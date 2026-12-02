import http from 'k6/http';
import { check, sleep } from 'k6';
import {
  BASE_URL,
  JSON_HEADERS,
  buildNextMatchAction,
  getProfileOptions,
  parseJson,
  uniqueId,
} from './common.js';

export const options = getProfileOptions();

const MAX_ACTIONS_PER_ITER = 12;

// Per-VU match state: each VU reuses its active match across iterations
// until match_finished, keeping active server sessions <= VU count.
let vuState = null;

export default function () {
  if (!vuState || !vuState.match_id || vuState.status === 'match_finished') {
    const createRes = http.post(
      `${BASE_URL}/api/v1/matches`,
      JSON.stringify({
        mode: 'quick_6',
        category: 'offline_player',
        player_name: uniqueId('k6_bot'),
        player_position: 0,
        bot_difficulty: 'player',
      }),
      { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/matches' } }
    );

    check(createRes, {
      'create match: status 201': (r) => r.status === 201,
    });

    vuState = parseJson(createRes, 'create_match');
    if (!vuState || !vuState.match_id) {
      vuState = null;
      sleep(0.2);
      return;
    }

    check(vuState, {
      'create match: has match_id and status': (s) =>
        typeof s.match_id === 'string' && typeof s.status === 'string',
    });
  }

  let actionsExecuted = 0;

  for (let step = 0; step < MAX_ACTIONS_PER_ITER; step++) {
    const next = buildNextMatchAction(vuState);
    if (!next) {
      break;
    }

    sleep(0.1);

    const matchId = vuState.match_id;
    if (next.kind === 'select_contract') {
      const res = http.post(
        `${BASE_URL}/api/v1/matches/${matchId}/contract`,
        JSON.stringify(next.payload),
        {
          headers: JSON_HEADERS,
          tags: { name: 'POST /api/v1/matches/:match_id/contract' },
        }
      );
      check(res, {
        'select contract: status 200': (r) => r.status === 200,
      });
      const body = parseJson(res, 'select_contract');
      if (!body || !body.match_state) {
        vuState = null;
        break;
      }
      vuState = body.match_state;
      actionsExecuted++;
    } else if (next.kind === 'play_action') {
      const res = http.post(
        `${BASE_URL}/api/v1/matches/${matchId}/play`,
        JSON.stringify(next.payload),
        {
          headers: JSON_HEADERS,
          tags: { name: 'POST /api/v1/matches/:match_id/play' },
        }
      );
      check(res, {
        'play action: status 200': (r) => r.status === 200,
      });
      const body = parseJson(res, 'play_action');
      if (!body || !body.match_state) {
        vuState = null;
        break;
      }
      vuState = body.match_state;
      actionsExecuted++;
    } else if (next.kind === 'next_deal') {
      const res = http.post(
        `${BASE_URL}/api/v1/matches/${matchId}/next-deal`,
        null,
        {
          headers: JSON_HEADERS,
          tags: { name: 'POST /api/v1/matches/:match_id/next-deal' },
        }
      );
      check(res, {
        'next deal: status 200': (r) => r.status === 200,
      });
      const nextState = parseJson(res, 'next_deal');
      if (!nextState) {
        vuState = null;
        break;
      }
      vuState = nextState;
      actionsExecuted++;
      break;
    }
  }

  check(actionsExecuted, {
    'gameplay: executed at least 1 turn': (n) => n >= 1,
  });

  if (vuState && vuState.status === 'match_finished') {
    vuState = null;
  }

  sleep(0.15);
}
