-- ============================================
-- CMPE 351 - PostgreSQL Database Project
-- Scenario S4 - Event Ticketing
-- Ladin Tickets
-- Milestone 2
-- Database Reset
-- ============================================

BEGIN;

DROP SCHEMA IF EXISTS ticket CASCADE;

CREATE SCHEMA ticket;

SET search_path TO ticket, public;

COMMIT;
