import http from 'k6/http';
import { check, group, sleep } from 'k6';
import {
  BASE_URL,
  JSON_HEADERS,
  getProfileOptions,
  parseJson,
  uniqueId,
} from './common.js';

export const options = getProfileOptions();

export default function () {
  const hostId = uniqueId('host');
  const guestId = uniqueId('guest');

  group('health', () => {
    const res = http.get(`${BASE_URL}/api/v1/health`, {
      tags: { name: 'GET /api/v1/health' },
    });
    check(res, {
      'health: status 200': (r) => r.status === 200,
    });
    parseJson(res, 'health');
  });

  sleep(0.15);

  let publicRoomId = null;
  group('create_and_list_public_room', () => {
    const createRes = http.post(
      `${BASE_URL}/api/v1/rooms`,
      JSON.stringify({
        visibility: 'public',
        mode: 'quick_6',
        player_id: hostId,
        player_name: `Host_${__VU}_${__ITER}`,
      }),
      { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/rooms (public)' } }
    );
    check(createRes, {
      'create public room: status 201': (r) => r.status === 201,
    });
    const created = parseJson(createRes, 'create_public_room');
    if (created && created.room_id) {
      publicRoomId = created.room_id;
    }

    sleep(0.1);

    const listRes = http.get(`${BASE_URL}/api/v1/rooms/public`, {
      tags: { name: 'GET /api/v1/rooms/public' },
    });
    check(listRes, {
      'list public rooms: status 200': (r) => r.status === 200,
    });
    const listBody = parseJson(listRes, 'list_public_rooms');
    check(listBody, {
      'list public rooms: rooms array': (b) => b && Array.isArray(b.rooms),
    });
  });

  if (publicRoomId) {
    const leaveRes = http.post(
      `${BASE_URL}/api/v1/rooms/${publicRoomId}/leave`,
      JSON.stringify({ player_id: hostId }),
      { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/rooms/:room_id/leave' } }
    );
    check(leaveRes, {
      'leave public room: status 200': (r) => r.status === 200,
    });
  }

  sleep(0.15);

  group('create_and_join_private_room', () => {
    const privRes = http.post(
      `${BASE_URL}/api/v1/rooms`,
      JSON.stringify({
        visibility: 'private',
        mode: 'standard_24',
        player_id: hostId,
        player_name: `PrivHost_${__VU}_${__ITER}`,
      }),
      { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/rooms (private)' } }
    );
    check(privRes, {
      'create private room: status 201': (r) => r.status === 201,
    });
    const privRoom = parseJson(privRes, 'create_private_room');

    if (privRoom && privRoom.code) {
      sleep(0.1);
      const joinRes = http.post(
        `${BASE_URL}/api/v1/rooms/join`,
        JSON.stringify({
          code: privRoom.code,
          player_id: guestId,
          player_name: `Guest_${__VU}_${__ITER}`,
        }),
        { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/rooms/join' } }
      );
      check(joinRes, {
        'join private room: status 200': (r) => r.status === 200,
      });
      const joined = parseJson(joinRes, 'join_private_room');
      check(joined, {
        'join private room: 2 players seated': (b) =>
          b && Array.isArray(b.players) && b.players.length === 2,
      });

      http.post(
        `${BASE_URL}/api/v1/rooms/${privRoom.room_id}/leave`,
        JSON.stringify({ player_id: guestId }),
        { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/rooms/:room_id/leave' } }
      );
      http.post(
        `${BASE_URL}/api/v1/rooms/${privRoom.room_id}/leave`,
        JSON.stringify({ player_id: hostId }),
        { headers: JSON_HEADERS, tags: { name: 'POST /api/v1/rooms/:room_id/leave' } }
      );
    }
  });

  sleep(0.15);

  group('stats_and_history', () => {
    const statsRes = http.get(`${BASE_URL}/api/v1/stats/${hostId}`, {
      tags: { name: 'GET /api/v1/stats/:player_id' },
    });
    check(statsRes, {
      'player stats: status 200': (r) => r.status === 200,
    });

    const historyRes = http.get(
      `${BASE_URL}/api/v1/history/players/${hostId}?limit=10&offset=0`,
      { tags: { name: 'GET /api/v1/history/players/:player_id' } }
    );
    check(historyRes, {
      'player history: status 200': (r) => r.status === 200,
    });
  });

  sleep(0.2);
}
