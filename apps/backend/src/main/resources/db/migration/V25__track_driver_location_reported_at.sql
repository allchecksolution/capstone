-- Existing reports use location_event_at as their original timestamp.
ALTER TABLE driver_dispatch_states ADD COLUMN location_reported_at TIMESTAMPTZ;
