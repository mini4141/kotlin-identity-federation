-- SCIM 2.0 resources owned by the hub (an application account per person, and groups)
CREATE TABLE scim_user (
    id           uuid PRIMARY KEY,
    user_name    varchar(200) NOT NULL UNIQUE,
    external_id  varchar(200),
    display_name varchar(200),
    email        varchar(320),
    active       boolean NOT NULL DEFAULT true,
    created      timestamptz NOT NULL DEFAULT now(),
    last_modified timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE scim_group (
    id           uuid PRIMARY KEY,
    display_name varchar(200) NOT NULL UNIQUE,
    created      timestamptz NOT NULL DEFAULT now(),
    last_modified timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE scim_group_member (
    group_id uuid NOT NULL REFERENCES scim_group (id) ON DELETE CASCADE,
    user_id  uuid NOT NULL REFERENCES scim_user (id) ON DELETE CASCADE,
    PRIMARY KEY (group_id, user_id)
);
