import http from 'k6/http';
import ws from 'k6/ws';
import { check, sleep } from 'k6';
import {
  BASE_URL,
  JSON_HEADERS,
  WS_URL,
  buildNextMatchAction,
  getProfileOptions,
  parseJson,
  uniqueId,
} from './common.js';

export const options = getProfileOptions({
  ws_connecting: ['p(95)<100'],
});

const MAX_WS_ACTIONS = 12;

// Per-VU match ID & status: reuse the active match across iterations
// until match_finished so active server sessions stay <= VU count.
let vuMatchId = null;
let vuMatchFinished = false;

export default function () {
  if (!vuMatchId || vuMatchFinished) {
    const createRes = http.post(
      `${BASE_URL}/api/v1/matches`,
      JSON.stringify({
        mode: 'quick_6',
        category: 'offline_player',
        player_name: uniqueId('k6_ws'),
        player_position: 0,
        bot_difficulty: 'player',
      }),
      { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/matches' } }
    );

    check(createRes, {
      'ws setup create match: status 201': (r) => r.status === 201,
    });

    const initial = parseJson(createRes, 'ws_setup_create_match');
    if (!initial || !initial.match_id) {
      vuMatchId = null;
      sleep(0.2);
      return;
    }
    vuMatchId = initial.match_id;
    vuMatchFinished = initial.status === 'match_finished';
  }

  const wsUrl = `${WS_URL}/api/v1/matches/${vuMatchId}/ws`;
  let receivedInitialState = false;
  let receivedActionResponse = false;
  let wsErrors = 0;
  let actionsSent = 0;

  const wsRes = ws.connect(
    wsUrl,
    { tags: { name: 'WS /api/v1/matches/:match_id/ws' } },
    (socket) => {
      socket.setTimeout(() => {
        socket.close();
      }, 8000);

      socket.on('message', (raw) => {
        let msg;
        try {
          msg = JSON.parse(raw);
        } catch (_) {
          wsErrors++;
          socket.close();
          return;
        }

        if (msg.type === 'error') {
          wsErrors++;
          socket.close();
          return;
        }

        if (msg.type === 'state') {
          receivedInitialState = true;
        } else if (msg.type === 'action_result') {
          receivedActionResponse = true;
        }

        const state = msg.match_state;
        if (!state) {
          socket.close();
          return;
        }

        if (state.status === 'match_finished') {
          vuMatchFinished = true;
          socket.close();
          return;
        }

        if (actionsSent >= MAX_WS_ACTIONS) {
          socket.close();
          return;
        }

        const next = buildNextMatchAction(state);
        if (!next) {
          socket.close();
          return;
        }

        actionsSent++;
        if (next.kind === 'select_contract') {
          socket.send(
            JSON.stringify({
              type: 'select_contract',
              contract: next.payload.contract,
            })
          );
        } else if (next.kind === 'play_action') {
          socket.send(
            JSON.stringify({
              type: 'play_action',
              action: next.payload.action,
              card: next.payload.card,
            })
          );
        } else if (next.kind === 'next_deal') {
          socket.send(JSON.stringify({ type: 'next_deal' }));
        }
      });

      socket.on('error', () => {
        wsErrors++;
      });
    }
  );

  check(wsRes, {
    'ws handshake: status 101': (r) => r && r.status === 101,
  });

  check(
    { receivedInitialState, receivedActionResponse, wsErrors, actionsSent },
    {
      'ws: received initial state': (s) => s.receivedInitialState,
      'ws: executed >= 1 action and received action_result': (s) =>
        s.actionsSent >= 1 && (s.receivedActionResponse || vuMatchFinished),
      'ws: zero protocol/rule errors': (s) => s.wsErrors === 0,
    }
  );

  sleep(0.15);
}
