CREATE TABLE IF NOT EXISTS seat_rooms (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  location text NOT NULL CHECK (location IN ('studentHall', 'tBuilding', 'rBuilding')),
  current_name text NOT NULL,
  UNIQUE (location, current_name)
);
-- statement-breakpoint
CREATE TABLE IF NOT EXISTS seat_observations (
  room_id bigint NOT NULL REFERENCES seat_rooms(id),
  location text NOT NULL CHECK (location IN ('studentHall', 'tBuilding', 'rBuilding')),
  room_name text NOT NULL,
  slot_at timestamptz NOT NULL,
  observed_at timestamptz NOT NULL,
  total integer NOT NULL CHECK (total > 0),
  used integer NOT NULL CHECK (used >= 0 AND used <= total),
  available integer NOT NULL CHECK (available >= 0 AND available <= total),
  PRIMARY KEY (room_id, slot_at)
);
-- statement-breakpoint
CREATE INDEX IF NOT EXISTS seat_observations_location_time ON seat_observations (location, observed_at DESC);
-- statement-breakpoint
CREATE TABLE IF NOT EXISTS seat_collection_runs (
  location text NOT NULL CHECK (location IN ('studentHall', 'tBuilding', 'rBuilding')),
  slot_at timestamptz NOT NULL,
  attempted_at timestamptz NOT NULL,
  status text NOT NULL CHECK (status IN ('success', 'fetch_error', 'parse_error')),
  PRIMARY KEY (location, slot_at)
);
