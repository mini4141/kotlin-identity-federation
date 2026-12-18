CREATE TABLE audit_event (
    id       bigserial PRIMARY KEY,
    ts       timestamptz NOT NULL DEFAULT now(),
    actor    varchar(200) NOT NULL,
    action   varchar(100) NOT NULL,
    protocol varchar(50)  NOT NULL,
    outcome  varchar(20)  NOT NULL,
    ip       varchar(64)
);
CREATE INDEX audit_event_ts ON audit_event (ts DESC);
