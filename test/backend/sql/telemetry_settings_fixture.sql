-- Local disposable-database prelude for the settings/telemetry assertions.
-- The hosted project provides pgcrypto as extensions.digest; this reproduces
-- only that dependency. It is not a production schema dump or Auth emulator.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
