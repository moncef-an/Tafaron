-- +goose Up
CREATE TABLE matches (
    id            CHAR(36)     CHARACTER SET ascii NOT NULL,
    mode          VARCHAR(32)  NOT NULL,
    category      VARCHAR(32)  NOT NULL,
    total_deals   INT          NOT NULL,
    winner_id     VARCHAR(36)  NULL,
    started_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    finished_at   TIMESTAMP    NULL,
    PRIMARY KEY (id),
    INDEX idx_matches_category (category),
    INDEX idx_matches_winner (winner_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE match_participants (
    id            BIGINT AUTO_INCREMENT PRIMARY KEY,
    match_id      CHAR(36)     CHARACTER SET ascii NOT NULL,
    player_id     VARCHAR(36)  NOT NULL,
    player_name   VARCHAR(64)  NOT NULL,
    position      TINYINT      NOT NULL,
    final_score   INT          NOT NULL,
    rank_pos      TINYINT      NOT NULL,
    is_winner     BOOLEAN      NOT NULL DEFAULT FALSE,
    INDEX idx_mp_match_id (match_id),
    INDEX idx_mp_player_id (player_id),
    CONSTRAINT fk_mp_match FOREIGN KEY (match_id) REFERENCES matches (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE match_deals (
    id            BIGINT AUTO_INCREMENT PRIMARY KEY,
    match_id      CHAR(36)     CHARACTER SET ascii NOT NULL,
    deal_number   INT          NOT NULL,
    series_number INT          NOT NULL,
    announcer     TINYINT      NOT NULL,
    contract_id   INT          NOT NULL,
    north_score   INT          NOT NULL,
    east_score    INT          NOT NULL,
    south_score   INT          NOT NULL,
    west_score    INT          NOT NULL,
    INDEX idx_md_match_id (match_id),
    CONSTRAINT fk_md_match FOREIGN KEY (match_id) REFERENCES matches (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE player_statistics (
    player_id       VARCHAR(36)  NOT NULL,
    category        VARCHAR(32)  NOT NULL,
    matches_played  INT          NOT NULL DEFAULT 0,
    matches_won     INT          NOT NULL DEFAULT 0,
    deals_played    INT          NOT NULL DEFAULT 0,
    total_points    INT          NOT NULL DEFAULT 0,
    best_score      INT          NOT NULL DEFAULT 0,
    updated_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (player_id, category),
    INDEX idx_ps_category (category)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- +goose Down
DROP TABLE IF EXISTS match_deals;
DROP TABLE IF EXISTS match_participants;
DROP TABLE IF EXISTS matches;
DROP TABLE IF EXISTS player_statistics;
