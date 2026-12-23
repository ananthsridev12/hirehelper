-- Only run this on a pre-existing database -- a fresh install already has
-- all of this via schema.sql.
--
-- Adds Firebase phone-OTP login/signup as an alternative to email+password
-- (see App\Core\FirebaseAuth and Api\AuthController::phoneVerify). Phone
-- becomes the lookup key for that flow, so it needs to be unique; if this
-- fails with a duplicate-key error, you have two existing accounts sharing
-- a phone number and need to resolve that manually first.
--
-- Run via phpMyAdmin -> Import, or:
--   mysql -u USER -p DBNAME < database/migrations/003_phone_auth.sql

ALTER TABLE users
    ADD COLUMN firebase_uid VARCHAR(128) NULL AFTER phone,
    ADD UNIQUE KEY uq_users_firebase_uid (firebase_uid),
    ADD UNIQUE KEY uq_users_phone (phone);
