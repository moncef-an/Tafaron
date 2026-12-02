import { check } from 'k6';

export const BASE_URL = (__ENV.BASE_URL || 'http://localhost:8080').replace(/\/+$/, '');
export const WS_URL = (__ENV.WS_URL || 'ws://localhost:8080').replace(/\/+$/, '');
export const PROFILE = (__ENV.PROFILE || 'smoke').toLowerCase();

export const JSON_HEADERS = {
  'Content-Type': 'application/json',
  Accept: 'application/json',
};

export function getProfileOptions(extraThresholds = {}) {
  let scenarioConfig;
  switch (PROFILE) {
    case 'load':
      scenarioConfig = {
        stages: [
          { duration: '20s', target: 50 },
          { duration: '1m', target: 50 },
          { duration: '20s', target: 0 },
        ],
      };
      break;
    case 'stress':
      scenarioConfig = {
        stages: [
          { duration: '20s', target: 50 },
          { duration: '30s', target: 150 },
          { duration: '30s', target: 300 },
          { duration: '20s', target: 0 },
        ],
      };
      break;
    case 'smoke':
    default:
      scenarioConfig = {
        vus: 3,
        duration: '30s',
      };
      break;
  }

  return Object.assign({}, scenarioConfig, {
    thresholds: Object.assign(
      {
        http_req_failed: ['rate<0.01'],
        http_req_duration: ['p(95)<200'],
        checks: ['rate>0.99'],
      },
      extraThresholds
    ),
  });
}

export function uniqueId(prefix) {
  return `${prefix}_vu${__VU}_it${__ITER}`;
}

export function parseJson(res, label) {
  let body = null;
  try {
    body = res.json();
  } catch (_) {
    body = null;
  }
  check(body, {
    [`${label}: valid JSON`]: (b) => b !== null && typeof b === 'object',
  });
  return body;
}

function normalizeContractId(raw) {
  return String(raw || '')
    .trim()
    .toLowerCase()
    .replace(/œ/g, 'oe')
    .replace(/é/g, 'e')
    .replace(/\s+/g, '_');
}

/**
 * Computes the next legal action from a MatchStateResponse payload.
 * Note: MatchService sets `is_human_turn` only when `status === 'playing_deal'`,
 * whereas `status === 'waiting_contract'` already means the human announcer must pick a contract.
 */
export function buildNextMatchAction(state) {
  if (!state || typeof state !== 'object') {
    return null;
  }

  if (state.status === 'match_finished') {
    return null;
  }

  if (state.status === 'waiting_contract') {
    const contracts = Array.isArray(state.unplayed_contracts)
      ? state.unplayed_contracts
      : [];
    if (contracts.length === 0) {
      return null;
    }
    return {
      kind: 'select_contract',
      payload: { contract: normalizeContractId(contracts[0]) },
    };
  }

  if (state.status === 'playing_deal' && state.is_human_turn) {
    if (state.must_pass) {
      return {
        kind: 'play_action',
        payload: { action: 'pass' },
      };
    }
    const legal = Array.isArray(state.legal_plays) ? state.legal_plays : [];
    if (legal.length === 0) {
      return null;
    }
    return {
      kind: 'play_action',
      payload: {
        action: 'play',
        card: legal[0],
      },
    };
  }

  if (state.status === 'deal_finished') {
    return {
      kind: 'next_deal',
      payload: {},
    };
  }

  return null;
}
