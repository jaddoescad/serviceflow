-- ServiceFlow schema-only baseline for a NEW Supabase installation.
-- No production records, private company sync, imported metrics or deployment secrets.
-- Do not apply this baseline over an existing installation.
SET check_function_bodies = false;
SET search_path = public, extensions;
CREATE SCHEMA IF NOT EXISTS private;
CREATE SCHEMA IF NOT EXISTS extensions;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;
CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions;

CREATE TABLE "private"."agent_keys" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "key_hash" text NOT NULL,
  "key_prefix" text NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "last_used_at" timestamp with time zone,
  "revoked_at" timestamp with time zone
);

ALTER TABLE "private"."agent_keys" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."booking_settings" (
  "org_id" uuid NOT NULL,
  "buffer_minutes" integer NOT NULL,
  "travel_minutes" integer NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."booking_settings" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."calendar_busy" (
  "user_id" uuid NOT NULL,
  "starts_at" timestamp with time zone NOT NULL,
  "ends_at" timestamp with time zone NOT NULL,
  "title" text,
  "location" text,
  "all_day" boolean NOT NULL
);

ALTER TABLE "private"."calendar_busy" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."calendar_connections" (
  "user_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "google_email" text,
  "refresh_token" text NOT NULL,
  "calendar_id" text NOT NULL,
  "sync_appointments" boolean NOT NULL,
  "sync_jobs" boolean NOT NULL,
  "status" text NOT NULL,
  "last_error" text,
  "connected_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "busy_synced_at" timestamp with time zone,
  "blocks_everyone" boolean NOT NULL
);

ALTER TABLE "private"."calendar_connections" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."calendar_event_links" (
  "user_id" uuid NOT NULL,
  "source_kind" text NOT NULL,
  "source_id" uuid NOT NULL,
  "google_event_id" text NOT NULL,
  "calendar_id" text NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."calendar_event_links" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."calendar_sync_queue" (
  "user_id" uuid NOT NULL,
  "source_kind" text NOT NULL,
  "source_id" uuid NOT NULL,
  "queued_at" timestamp with time zone NOT NULL,
  "attempts" integer NOT NULL,
  "lease_until" timestamp with time zone,
  "last_error" text
);

ALTER TABLE "private"."calendar_sync_queue" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."integration_events" (
  "id" uuid NOT NULL,
  "provider" text NOT NULL,
  "event_key" text NOT NULL,
  "event_type" text NOT NULL,
  "entity_type" text,
  "entity_id" text,
  "occurred_at" timestamp with time zone,
  "payload" jsonb NOT NULL,
  "payload_sha256" text,
  "processing_status" text NOT NULL,
  "error_code" text,
  "is_test" boolean NOT NULL,
  "attempt_count" integer NOT NULL,
  "received_at" timestamp with time zone NOT NULL,
  "processed_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "private"."integration_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."lead_intake_deliveries" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "source" text NOT NULL,
  "status" text NOT NULL,
  "dedupe_key" text,
  "lead_id" uuid,
  "summary" text,
  "error" text,
  "payload" jsonb NOT NULL,
  "received_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."lead_intake_deliveries" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."lead_intake_tokens" (
  "org_id" uuid NOT NULL,
  "token" text NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "created_by" uuid
);

ALTER TABLE "private"."lead_intake_tokens" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."org_messaging" (
  "org_id" uuid NOT NULL,
  "quo_api_key" text,
  "quo_from_number" text,
  "reply_to_email" text,
  "updated_at" timestamp with time zone NOT NULL,
  "quo_webhook_token" text NOT NULL,
  "quo_webhook_secret" text,
  "last_text_received_at" timestamp with time zone,
  "last_email_received_at" timestamp with time zone,
  "quo_phone_number_id" text,
  "quo_line_name" text,
  "quo_webhook_id" text,
  "quo_sync_status" text,
  "quo_sync_cursor" jsonb,
  "quo_sync_since" timestamp with time zone,
  "quo_sync_started_at" timestamp with time zone,
  "quo_sync_finished_at" timestamp with time zone,
  "quo_sync_error" text,
  "quo_sync_lease_until" timestamp with time zone,
  "quo_synced_conversations" integer NOT NULL,
  "quo_call_webhook_id" text,
  "quo_call_webhook_secret" text
);

ALTER TABLE "private"."org_messaging" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."org_stripe" (
  "org_id" uuid NOT NULL,
  "secret_key" text,
  "webhook_secret" text,
  "accept_cards" boolean NOT NULL,
  "card_fee_percent" numeric(4,2) NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."org_stripe" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."photo_annotation_history" (
  "media_id" uuid NOT NULL,
  "revision" uuid NOT NULL,
  "previous_revision" text,
  "document" jsonb NOT NULL,
  "actor_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "private"."photo_annotation_history" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."stripe_events" (
  "event_id" text NOT NULL,
  "org_id" uuid NOT NULL,
  "invoice_id" uuid,
  "outcome" text NOT NULL,
  "received_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."stripe_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."team_availability" (
  "org_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "takes_bookings" boolean NOT NULL,
  "hours" jsonb NOT NULL,
  "max_per_day" integer,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "private"."team_availability" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."travel_times" (
  "from_key" text NOT NULL,
  "to_key" text NOT NULL,
  "seconds" integer NOT NULL,
  "fetched_at" timestamp with time zone NOT NULL,
  "meters" integer
);

ALTER TABLE "private"."travel_times" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "private"."workflow_settings" (
  "org_id" uuid NOT NULL,
  "prompt" text NOT NULL,
  "skills" jsonb NOT NULL,
  "appointment_minutes" integer NOT NULL,
  "updated_by" uuid,
  "updated_at" timestamp with time zone NOT NULL,
  "follow_up_max" integer NOT NULL,
  "service_area" jsonb
);

ALTER TABLE "private"."workflow_settings" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."app_config" (
  "id" text NOT NULL,
  "schema_version" integer NOT NULL,
  "maintenance_mode" boolean NOT NULL,
  "minimum_mobile_version" text NOT NULL,
  "settings" jsonb NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."app_config" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."appointment_requests" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "contact_id" uuid NOT NULL,
  "project_id" uuid,
  "preferred_times" jsonb NOT NULL,
  "note" text,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."appointment_requests" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."appointments" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "project_id" uuid NOT NULL,
  "title" text NOT NULL,
  "starts_at" timestamp with time zone NOT NULL,
  "ends_at" timestamp with time zone NOT NULL,
  "assigned_to" uuid,
  "location" text,
  "notes" text,
  "status" text NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "kind" text NOT NULL,
  "message_rule_ids" uuid[]
);

ALTER TABLE "public"."appointments" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."catalog_items" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "description" text NOT NULL,
  "unit_price_cents" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."catalog_items" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."change_orders" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "job_id" uuid NOT NULL,
  "number" integer NOT NULL,
  "name" text NOT NULL,
  "status" text NOT NULL,
  "line_items" jsonb NOT NULL,
  "tax_rate_percent" numeric(6,3) NOT NULL,
  "amount_cents" bigint NOT NULL,
  "tax_cents" bigint NOT NULL,
  "intro" text,
  "public_token" text,
  "sent_at" timestamp with time zone,
  "viewed_at" timestamp with time zone,
  "signed_name" text,
  "signed_at" timestamp with time zone,
  "declined_at" timestamp with time zone,
  "decline_reason" text,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "signature_image" text
);

ALTER TABLE "public"."change_orders" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."company_documents" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "storage_path" text NOT NULL,
  "mime_type" text,
  "byte_size" bigint NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."company_documents" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."contacts" (
  "id" uuid NOT NULL,
  "kind" text NOT NULL,
  "dripjobs_contact_id" text,
  "name" text NOT NULL,
  "email" text,
  "phone" text,
  "normalized_email" text,
  "normalized_phone" text,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL,
  "preferred_language" text
);

ALTER TABLE "public"."contacts" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."conversation_messages" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "conversation_id" uuid NOT NULL,
  "direction" text NOT NULL,
  "channel" text NOT NULL,
  "from_address" text,
  "to_address" text,
  "subject" text,
  "body" text NOT NULL,
  "attachments" jsonb NOT NULL,
  "record_id" uuid,
  "reply_to_message" uuid,
  "provider_message_id" text,
  "received_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "call" jsonb
);

ALTER TABLE "public"."conversation_messages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."conversations" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "contact_id" uuid,
  "handle" text,
  "is_unread" boolean NOT NULL,
  "last_message_at" timestamp with time zone,
  "last_message_preview" text,
  "last_message_channel" text,
  "last_message_direction" text,
  "created_at" timestamp with time zone NOT NULL,
  "name" text,
  "agent_closed_at" timestamp with time zone,
  "agent_closed_reason" text
);

ALTER TABLE "public"."conversations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."crew_members" (
  "crew_id" uuid NOT NULL,
  "employee_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."crew_members" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."crews" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "color" text NOT NULL,
  "lead_employee_id" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."crews" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."customer_portals" (
  "contact_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "token" text NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."customer_portals" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."deal_settings" (
  "record_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "salesperson_id" uuid,
  "project_manager_id" uuid,
  "drips_paused" boolean NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."deal_settings" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."document_assets" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "document_kind" text NOT NULL,
  "document_id" uuid NOT NULL,
  "kind" text NOT NULL,
  "name" text NOT NULL,
  "storage_path" text NOT NULL,
  "mime_type" text,
  "byte_size" bigint NOT NULL,
  "position" integer NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."document_assets" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."drip_enrollments" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "record_id" uuid NOT NULL,
  "stage_id" uuid NOT NULL,
  "entered_at" timestamp with time zone NOT NULL,
  "left_at" timestamp with time zone
);

ALTER TABLE "public"."drip_enrollments" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."drip_steps" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "stage_id" uuid NOT NULL,
  "position" integer NOT NULL,
  "delay_minutes" integer NOT NULL,
  "channel" text NOT NULL,
  "subject" text,
  "body" text NOT NULL,
  "is_enabled" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."drip_steps" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."employee_location_points" (
  "id" uuid NOT NULL,
  "client_event_id" text NOT NULL,
  "employee_id" uuid NOT NULL,
  "time_entry_id" uuid,
  "client_entry_id" text NOT NULL,
  "job_id" uuid,
  "latitude" double precision NOT NULL,
  "longitude" double precision NOT NULL,
  "accuracy_meters" double precision,
  "speed_mps" double precision,
  "heading_degrees" double precision,
  "is_mocked" boolean,
  "tracking_mode" text NOT NULL,
  "event_type" text NOT NULL,
  "distance_from_job_meters" integer,
  "is_on_site" boolean,
  "captured_at" timestamp with time zone NOT NULL,
  "received_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."employee_location_points" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."employee_pay_rates" (
  "id" uuid NOT NULL,
  "employee_id" uuid NOT NULL,
  "hourly_rate_cents" integer NOT NULL,
  "effective_from" date NOT NULL,
  "notes" text,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."employee_pay_rates" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."employee_tracking_status" (
  "employee_id" uuid NOT NULL,
  "employee_email" text,
  "employee_name" text,
  "time_entry_id" uuid,
  "client_entry_id" text,
  "job_id" uuid,
  "job_name" text,
  "job_address" text,
  "latitude" double precision,
  "longitude" double precision,
  "accuracy_meters" double precision,
  "last_location_at" timestamp with time zone,
  "last_sync_at" timestamp with time zone,
  "tracking_mode" text NOT NULL,
  "task_status" text NOT NULL,
  "permission_foreground" boolean,
  "permission_background" boolean,
  "platform" text,
  "app_version" text,
  "last_error_code" text,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."employee_tracking_status" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."employees" (
  "id" uuid NOT NULL,
  "email" text,
  "full_name" text,
  "role" text NOT NULL,
  "is_active" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "phone" text,
  "job_title" text
);

ALTER TABLE "public"."employees" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."invoice_payments" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "invoice_id" uuid NOT NULL,
  "amount_cents" bigint NOT NULL,
  "paid_on" date NOT NULL,
  "method" text NOT NULL,
  "reference" text,
  "note" text,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "source" text NOT NULL,
  "fee_cents" bigint NOT NULL
);

ALTER TABLE "public"."invoice_payments" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."invoices" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "job_id" uuid NOT NULL,
  "number" integer NOT NULL,
  "name" text NOT NULL,
  "kind" text NOT NULL,
  "status" text NOT NULL,
  "line_items" jsonb NOT NULL,
  "tax_rate_percent" numeric(6,3) NOT NULL,
  "amount_cents" bigint NOT NULL,
  "tax_cents" bigint NOT NULL,
  "issued_on" date NOT NULL,
  "due_on" date,
  "notes" text,
  "public_token" text,
  "sent_at" timestamp with time zone,
  "viewed_at" timestamp with time zone,
  "source_quote_id" uuid,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."invoices" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."job_assignments" (
  "id" uuid NOT NULL,
  "job_id" uuid NOT NULL,
  "employee_id" uuid NOT NULL,
  "status" text NOT NULL,
  "assigned_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."job_assignments" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."job_budgets" (
  "id" uuid NOT NULL,
  "job_id" uuid NOT NULL,
  "quote_id" uuid,
  "version" integer NOT NULL,
  "status" text NOT NULL,
  "budget_minutes" integer,
  "calculated_minutes" integer,
  "hourly_rate_cents" integer,
  "amount_including_tax_cents" bigint,
  "labour_allocation_percent" numeric(6,3) NOT NULL,
  "actual_labour_cost_cents" bigint,
  "instructions" text,
  "notes" text,
  "closed_at" timestamp with time zone,
  "closed_by" uuid,
  "source" text NOT NULL,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "production_month" date,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."job_budgets" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."job_crews" (
  "job_id" uuid NOT NULL,
  "crew_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "assigned_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."job_crews" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."job_issues" (
  "id" uuid NOT NULL,
  "client_id" text,
  "job_id" uuid NOT NULL,
  "task_id" uuid,
  "employee_id" uuid,
  "issue_type" text NOT NULL,
  "reason" text NOT NULL,
  "note" text,
  "minutes_over" integer,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."job_issues" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."job_media" (
  "id" uuid NOT NULL,
  "job_id" uuid,
  "object_key" text NOT NULL,
  "media_type" text NOT NULL,
  "mime_type" text NOT NULL,
  "original_filename" text,
  "byte_size" bigint NOT NULL,
  "width" integer,
  "height" integer,
  "duration_ms" bigint,
  "captured_at" timestamp with time zone,
  "uploaded_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "source_provider" text NOT NULL,
  "source_id" text,
  "source_project_id" text,
  "source_metadata" jsonb NOT NULL,
  "lead_id" uuid,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."job_media" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."job_tasks" (
  "id" uuid NOT NULL,
  "job_id" uuid NOT NULL,
  "budget_id" uuid,
  "source_kind" text NOT NULL,
  "source_item_id" text NOT NULL,
  "title" text NOT NULL,
  "notes" text,
  "budget_minutes" integer,
  "calculated_minutes" integer,
  "sort_order" integer NOT NULL,
  "status" text NOT NULL,
  "completed_by" uuid,
  "completed_at" timestamp with time zone,
  "versions" jsonb NOT NULL,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."job_tasks" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."jobs" (
  "id" uuid NOT NULL,
  "contact_id" uuid NOT NULL,
  "lead_id" uuid,
  "accepted_quote_id" uuid,
  "name" text NOT NULL,
  "status" text NOT NULL,
  "contract_amount_cents" bigint NOT NULL,
  "address_line_1" text,
  "address_line_2" text,
  "city" text,
  "province" text,
  "postal_code" text,
  "country" text NOT NULL,
  "formatted_address" text,
  "latitude" double precision,
  "longitude" double precision,
  "companycam_project_ids" text[] NOT NULL,
  "scheduled_on" date,
  "started_on" date,
  "completed_on" date,
  "archived_at" timestamp with time zone,
  "is_feed_visible" boolean NOT NULL,
  "source" text NOT NULL,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "production_month" date,
  "scheduled_end_on" date,
  "org_id" uuid NOT NULL,
  "scheduled_start_time" time without time zone,
  "scheduled_end_time" time without time zone
);

ALTER TABLE "public"."jobs" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."lead_openings" (
  "lead_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "opened_by" uuid,
  "opened_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."lead_openings" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."leads" (
  "id" uuid NOT NULL,
  "contact_id" uuid NOT NULL,
  "dripjobs_deal_id" text,
  "status" text NOT NULL,
  "pipeline_stage_raw" text,
  "source" text,
  "normalized_channel" text NOT NULL,
  "address" text,
  "city" text,
  "province" text,
  "postal_code" text,
  "estimate_scheduled_on" date,
  "estimate_appointment_on" date,
  "is_interior" boolean NOT NULL,
  "is_exterior" boolean NOT NULL,
  "is_cabinets" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "captured_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "metadata" jsonb NOT NULL,
  "dripjobs_sales_deal_id" text,
  "marketing_eligible" boolean NOT NULL,
  "marketing_exclusion_reason" text,
  "org_id" uuid NOT NULL,
  "agent_handoff_at" timestamp with time zone,
  "agent_handoff_reason" text
);

ALTER TABLE "public"."leads" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."location_alerts" (
  "id" uuid NOT NULL,
  "employee_id" uuid NOT NULL,
  "time_entry_id" uuid NOT NULL,
  "stale_since" timestamp with time zone NOT NULL,
  "last_notified_at" timestamp with time zone,
  "resolved_at" timestamp with time zone,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."location_alerts" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."media_creator_links" (
  "source_provider" text NOT NULL,
  "creator_id" text NOT NULL,
  "employee_id" uuid NOT NULL,
  "verified_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."media_creator_links" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."message_opt_outs" (
  "contact_id" uuid NOT NULL,
  "channel" text NOT NULL,
  "org_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "category" text NOT NULL
);

ALTER TABLE "public"."message_opt_outs" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."notifications" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "kind" text NOT NULL,
  "title" text NOT NULL,
  "body" text,
  "link" text,
  "record_id" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "read_at" timestamp with time zone
);

ALTER TABLE "public"."notifications" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."org_invitations" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "email" text,
  "role" text NOT NULL,
  "code_hash" text,
  "invited_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "expires_at" timestamp with time zone NOT NULL,
  "accepted_at" timestamp with time zone,
  "accepted_by" uuid,
  "revoked_at" timestamp with time zone
);

ALTER TABLE "public"."org_invitations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."org_members" (
  "org_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "role" text NOT NULL,
  "is_active" boolean NOT NULL,
  "job_title" text,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."org_members" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."organizations" (
  "id" uuid NOT NULL,
  "name" text NOT NULL,
  "slug" text NOT NULL,
  "trade" text,
  "timezone" text NOT NULL,
  "phone" text,
  "address" text,
  "status" text NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "settings" jsonb NOT NULL
);

ALTER TABLE "public"."organizations" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."outbound_messages" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "record_id" uuid,
  "contact_id" uuid,
  "enrollment_id" uuid,
  "drip_step_id" uuid,
  "channel" text NOT NULL,
  "subject" text,
  "body" text NOT NULL,
  "status" text NOT NULL,
  "scheduled_for" timestamp with time zone NOT NULL,
  "sent_at" timestamp with time zone,
  "error" text,
  "provider_message_id" text,
  "lease_until" timestamp with time zone,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "appointment_id" uuid,
  "reminder_rule_id" uuid,
  "document_kind" text,
  "document_id" uuid,
  "to_override" text,
  "conversation_id" uuid,
  "delivered_at" timestamp with time zone,
  "attachments" jsonb NOT NULL,
  "sent_by_agent" boolean NOT NULL
);

ALTER TABLE "public"."outbound_messages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."pipeline_placements" (
  "record_id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "stage_id" uuid NOT NULL,
  "moved_at" timestamp with time zone NOT NULL,
  "moved_by" uuid
);

ALTER TABLE "public"."pipeline_placements" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."pipeline_stages" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "pipeline" text NOT NULL,
  "name" text NOT NULL,
  "position" integer NOT NULL,
  "record_status" text NOT NULL,
  "is_closed" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "drips_enabled" boolean NOT NULL
);

ALTER TABLE "public"."pipeline_stages" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."pipeline_views" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "user_id" uuid NOT NULL,
  "pipeline" text NOT NULL,
  "name" text NOT NULL,
  "config" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."pipeline_views" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."platform_admins" (
  "user_id" uuid NOT NULL,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."platform_admins" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_document_folders" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "project_id" uuid NOT NULL,
  "name" text NOT NULL,
  "created_by" uuid,
  "updated_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."project_document_folders" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_document_templates" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "body_html" text NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."project_document_templates" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_documents" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "project_id" uuid NOT NULL,
  "folder_id" uuid,
  "name" text NOT NULL,
  "kind" text NOT NULL,
  "storage_path" text,
  "body_html" text,
  "mime_type" text,
  "byte_size" bigint NOT NULL,
  "created_by" uuid,
  "updated_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "source_provider" text,
  "source_id" text
);

ALTER TABLE "public"."project_documents" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_label_links" (
  "project_id" uuid NOT NULL,
  "label_id" uuid NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."project_label_links" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_labels" (
  "id" uuid NOT NULL,
  "name" text NOT NULL,
  "color" text NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."project_labels" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_notes" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "project_id" uuid NOT NULL,
  "body" text NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."project_notes" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."project_workspace" (
  "project_id" uuid NOT NULL,
  "job_id" uuid,
  "lead_id" uuid,
  "name" text,
  "archived_at" timestamp with time zone,
  "trashed_at" timestamp with time zone,
  "updated_at" timestamp with time zone NOT NULL,
  "description" text,
  "cover_media_id" uuid,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."project_workspace" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."proposal_templates" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "line_items" jsonb NOT NULL,
  "tax_rate_percent" numeric(6,3) NOT NULL,
  "deposit_percent" numeric(6,3),
  "deposit_cents" bigint,
  "intro" text,
  "terms" text,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "packages" jsonb NOT NULL,
  "selected_package_id" text,
  "discount_percent" numeric,
  "discount_cents" bigint
);

ALTER TABLE "public"."proposal_templates" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."push_tokens" (
  "id" uuid NOT NULL,
  "employee_id" uuid NOT NULL,
  "expo_push_token" text NOT NULL,
  "platform" text NOT NULL,
  "device_push_token" text,
  "app_version" text,
  "is_active" boolean NOT NULL,
  "last_registered_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."push_tokens" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."quotes" (
  "id" uuid NOT NULL,
  "lead_id" uuid NOT NULL,
  "dripjobs_proposal_id" text,
  "name" text NOT NULL,
  "status" text NOT NULL,
  "amount_cents" bigint NOT NULL,
  "tax_cents" bigint NOT NULL,
  "calculator_doc" jsonb,
  "accepted_at" timestamp with time zone,
  "valid_until" date,
  "source" text NOT NULL,
  "metadata" jsonb NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL,
  "line_items" jsonb NOT NULL,
  "tax_rate_percent" numeric(6,3) NOT NULL,
  "deposit_percent" numeric(6,3),
  "deposit_cents" bigint,
  "intro" text,
  "terms" text,
  "public_token" text,
  "sent_at" timestamp with time zone,
  "viewed_at" timestamp with time zone,
  "signed_name" text,
  "signed_at" timestamp with time zone,
  "declined_at" timestamp with time zone,
  "decline_reason" text,
  "template_id" uuid,
  "include_company_documents" boolean NOT NULL,
  "signature_image" text,
  "packages" jsonb NOT NULL,
  "selected_package_id" text,
  "discount_percent" numeric,
  "discount_cents" bigint
);

ALTER TABLE "public"."quotes" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."reminder_rules" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "target" text NOT NULL,
  "appointment_kind" text,
  "trigger" text NOT NULL,
  "offset_minutes" integer NOT NULL,
  "channel" text NOT NULL,
  "subject" text,
  "body" text NOT NULL,
  "is_enabled" boolean NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "checked_by_default" boolean NOT NULL
);

ALTER TABLE "public"."reminder_rules" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."task_templates" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "name" text NOT NULL,
  "items" jsonb NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."task_templates" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."time_entries" (
  "id" uuid NOT NULL,
  "client_entry_id" text,
  "employee_id" uuid,
  "job_id" uuid,
  "employee_email" text,
  "employee_name" text,
  "job_name" text NOT NULL,
  "job_address" text,
  "original_started_at" timestamp with time zone,
  "started_at" timestamp with time zone NOT NULL,
  "start_edited_at" timestamp with time zone,
  "ended_at" timestamp with time zone,
  "status" text NOT NULL,
  "clock_in_latitude" double precision,
  "clock_in_longitude" double precision,
  "clock_out_latitude" double precision,
  "clock_out_longitude" double precision,
  "last_distance_meters" integer,
  "is_on_site" boolean,
  "segments" jsonb NOT NULL,
  "adjustment_history" jsonb NOT NULL,
  "notes" text,
  "approved_at" timestamp with time zone,
  "approved_by" uuid,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."time_entries" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."time_entry_events" (
  "id" uuid NOT NULL,
  "time_entry_id" uuid,
  "client_entry_id" text NOT NULL,
  "employee_id" uuid NOT NULL,
  "event_type" text NOT NULL,
  "captured_at" timestamp with time zone NOT NULL,
  "received_at" timestamp with time zone NOT NULL,
  "source" text NOT NULL,
  "metadata" jsonb NOT NULL,
  "org_id" uuid NOT NULL
);

ALTER TABLE "public"."time_entry_events" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."workflow_cards" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "lead_id" uuid,
  "conversation_id" uuid,
  "kind" text NOT NULL,
  "stage" text NOT NULL,
  "reason" text,
  "suggestion" jsonb,
  "suggested_at" timestamp with time zone,
  "activity_at" timestamp with time zone NOT NULL,
  "created_at" timestamp with time zone NOT NULL,
  "updated_at" timestamp with time zone NOT NULL,
  "offered" jsonb NOT NULL,
  "follow_up_at" timestamp with time zone,
  "address_check" jsonb
);

ALTER TABLE "public"."workflow_cards" ENABLE ROW LEVEL SECURITY;

CREATE TABLE "public"."workflow_events" (
  "id" uuid NOT NULL,
  "org_id" uuid NOT NULL,
  "card_id" uuid NOT NULL,
  "kind" text NOT NULL,
  "summary" text,
  "actor" uuid,
  "created_at" timestamp with time zone NOT NULL
);

ALTER TABLE "public"."workflow_events" ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION private.accept_change_order(requested_token text, requested_signer text, requested_selected text[] DEFAULT '{}'::text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_order public.change_orders%rowtype;
  signer text := btrim(coalesce(requested_signer, ''));
  chosen jsonb;
  sums record;
  new_amount bigint;
begin
  select * into found_order from public.change_orders
  where public_token = requested_token and char_length(requested_token) >= 12
  for update;
  if not found then
    raise exception 'Change order not found.' using errcode = 'P0002';
  end if;
  if found_order.status = 'accepted' then
    return;
  end if;
  if found_order.status <> 'sent' then
    raise exception 'This change order is no longer open.' using errcode = '22023';
  end if;
  if signer = '' or char_length(signer) > 200 then
    raise exception 'Type your full name to sign.' using errcode = '22023';
  end if;
  perform set_config('serviceflow.org_id', found_order.org_id::text, true);

  select coalesce(jsonb_agg(case when (e.item ->> 'optional')::boolean
      then jsonb_set(e.item, '{selected}',
        to_jsonb((e.item ->> 'id') = any(coalesce(requested_selected, '{}'))))
      else e.item end order by e.position), '[]'::jsonb)
  into chosen
  from jsonb_array_elements(found_order.line_items) with ordinality as e(item, position);
  select * into sums from private.line_item_totals(chosen, found_order.tax_rate_percent);

  update public.change_orders set line_items = chosen, amount_cents = sums.total_cents,
    tax_cents = sums.tax_cents, status = 'accepted', signed_name = signer, signed_at = now(),
    updated_at = now()
  where id = found_order.id;
  update public.jobs set contract_amount_cents = contract_amount_cents + sums.total_cents,
    updated_at = now()
  where id = found_order.job_id
  returning contract_amount_cents into new_amount;
  perform private.ensure_default_job_budget(found_order.job_id, new_amount);
end
$function$;

CREATE OR REPLACE FUNCTION private.accept_proposal(requested_token text, requested_signer text, requested_selected text[], requested_package text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_quote public.quotes%rowtype;
  signer text := btrim(coalesce(requested_signer, ''));
  chosen_package_id text;
  chosen jsonb;
  sums record;
begin
  select * into found_quote from public.quotes
  where public_token = requested_token and char_length(requested_token) >= 12
  for update;
  if not found then
    raise exception 'Proposal not found.' using errcode = 'P0002';
  end if;
  if found_quote.status = 'accepted' then
    return;
  end if;
  if found_quote.status <> 'sent' then
    raise exception 'This proposal is no longer open. Contact us for an updated one.' using errcode = '22023';
  end if;
  if private.proposal_expired(found_quote.org_id, found_quote.valid_until) then
    raise exception 'This proposal expired. Contact us for an updated one.' using errcode = '22023';
  end if;
  if signer = '' or char_length(signer) > 200 then
    raise exception 'Type your full name to sign.' using errcode = '22023';
  end if;
  if jsonb_array_length(found_quote.packages) > 0 then
    select p ->> 'id' into chosen_package_id from jsonb_array_elements(found_quote.packages) p
    where p ->> 'id' = requested_package;
    if chosen_package_id is null then
      raise exception 'Choose one package to approve.' using errcode = '22023';
    end if;
  end if;
  perform set_config('serviceflow.org_id', found_quote.org_id::text, true);

  select coalesce(jsonb_agg(case
      when nullif(e.item ->> 'packageId', '') is not null
        then jsonb_set(e.item, '{selected}', to_jsonb(coalesce((e.item ->> 'packageId') = chosen_package_id, false)))
      when (e.item ->> 'optional')::boolean
        then jsonb_set(e.item, '{selected}',
          to_jsonb((e.item ->> 'id') = any(coalesce(requested_selected, '{}'))))
      else e.item end order by e.position), '[]'::jsonb)
  into chosen
  from jsonb_array_elements(found_quote.line_items) with ordinality as e(item, position);
  select * into sums from private.line_item_totals(chosen, found_quote.tax_rate_percent,
    found_quote.discount_percent, found_quote.discount_cents);

  update public.quotes set line_items = chosen, selected_package_id = chosen_package_id,
    amount_cents = sums.total_cents, tax_cents = sums.tax_cents, status = 'accepted', accepted_at = now(),
    signed_name = signer, signed_at = now(), updated_at = now()
  where id = found_quote.id;
  perform private.draft_deposit_invoice(found_quote.id, private.create_job_from_proposal(found_quote.id));
end
$function$;

CREATE OR REPLACE FUNCTION private.acting_member()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(private.is_org_member(coalesce(
    nullif(current_setting('serviceflow.org_id', true), '')::uuid,
    (select case when count(*) = 1 then (array_agg(o))[1] end from private.my_org_ids() o)
  )), false)
$function$;

CREATE OR REPLACE FUNCTION private.acting_org_id()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  context_org text := nullif(current_setting('serviceflow.org_id', true), '');
  membership_count integer;
  only_org uuid;
begin
  if context_org is not null then
    return context_org::uuid;
  end if;
  if auth.uid() is null then
    raise exception 'Explicit company context is required.' using errcode = '42501';
  end if;
  select count(*), (array_agg(org_id))[1] into membership_count, only_org
  from private.my_org_ids() org_id;
  if membership_count = 1 then
    return only_org;
  elsif membership_count = 0 then
    raise exception 'You are not an active member of a company.' using errcode = '42501';
  end if;
  raise exception 'Choose which company this is for.' using errcode = '22023';
end
$function$;

CREATE OR REPLACE FUNCTION private.add_job_document_templates()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.archived_at is null and new.status not in ('completed', 'archived', 'cancelled') then
    insert into public.project_documents (project_id, name, kind, body_html, mime_type, byte_size, created_by, updated_by)
    select new.id, t.name, 'page', page.body_html, 'text/html', char_length(page.body_html), null, null
    from public.project_document_templates t
    cross join lateral (
      select coalesce((
        select d.body_html from public.project_documents d
        where new.lead_id is not null and d.project_id = new.lead_id and d.kind = 'page' and d.name = t.name
        order by d.updated_at desc
        limit 1
      ), t.body_html) as body_html
    ) page
    where t.org_id = new.org_id
    order by t.created_at;
  end if;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.add_lead_document_templates()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.status in ('new', 'contacted', 'estimate_scheduled', 'estimated', 'proposal_sent') then
    insert into public.project_documents (project_id, name, kind, body_html, mime_type, byte_size, created_by, updated_by)
    select new.id, t.name, 'page', t.body_html, 'text/html', char_length(t.body_html), null, null
    from public.project_document_templates t
    where t.org_id = new.org_id
    order by t.created_at;
  end if;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.agent_inquiry(company uuid, requested_conversation uuid, acting boolean)
 RETURNS conversations
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype;
begin
  select * into conversation from public.conversations where id = requested_conversation and org_id = company;
  if not found then
    raise exception 'No conversation with that id.' using errcode = 'P0002';
  end if;
  if conversation.contact_id is not null then
    raise exception 'This number is already a customer; use their lead (list_new_leads) or hand off.' using errcode = '22023';
  end if;
  if conversation.handle is null or conversation.handle like '%@%' then
    raise exception 'This conversation has no phone number.' using errcode = '22023';
  end if;
  if acting and conversation.agent_closed_at is not null then
    raise exception 'This conversation was closed or handed to a person; leave it.' using errcode = '42501';
  end if;
  return conversation;
end
$function$;

CREATE OR REPLACE FUNCTION private.agent_lead(company uuid, requested_lead uuid, acting boolean)
 RETURNS leads
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  deal public.leads%rowtype;
begin
  select * into deal from public.leads where id = requested_lead and org_id = company;
  if not found then
    raise exception 'No lead with that id.' using errcode = 'P0002';
  end if;
  if acting and deal.agent_handoff_at is not null then
    raise exception 'This lead was handed to a person; leave it to them.' using errcode = '42501';
  end if;
  if acting and deal.status in ('won', 'lost', 'cancelled') then
    raise exception 'This lead is closed.' using errcode = '42501';
  end if;
  return deal;
end
$function$;

CREATE OR REPLACE FUNCTION private.agent_message_text(channel text, direction text, body text, call jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case
    when channel <> 'call' then body
    when nullif(btrim(call #>> '{voicemail,transcript}'), '') is not null
      then 'Voicemail: ' || btrim(call #>> '{voicemail,transcript}')
    else private.call_preview(direction, call) end
$function$;

CREATE OR REPLACE FUNCTION private.apply_invoice_payment(target invoices, amount bigint, received_on date, payment_method text, payment_reference text, payment_note text, payment_source text DEFAULT 'manual'::text, card_fee bigint DEFAULT 0)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  payment_id uuid := gen_random_uuid();
begin
  insert into public.invoice_payments (
    id, org_id, invoice_id, amount_cents, paid_on, method, reference, note, source, fee_cents)
  values (payment_id, target.org_id, target.id, amount, coalesce(received_on, current_date), payment_method,
    nullif(btrim(payment_reference), ''), nullif(btrim(payment_note), ''), payment_source,
    greatest(coalesce(card_fee, 0), 0));
  -- Recording a payment means the customer has the invoice.
  if target.status = 'draft' then
    update public.invoices set status = 'sent', sent_at = coalesce(sent_at, now()),
      public_token = coalesce(public_token, private.new_public_token()), updated_at = now()
    where id = target.id;
  else
    update public.invoices set updated_at = now() where id = target.id;
  end if;
  return payment_id;
end
$function$;

CREATE OR REPLACE FUNCTION private.archived_deal_stage(company uuid, raw_stage text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.id
  from public.pipeline_stages s
  where s.org_id = company and s.pipeline = 'sales'
  order by lower(s.name) = lower(btrim(coalesce(raw_stage, ''))) desc, s.position
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.backfill_calendar(target_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conn private.calendar_connections%rowtype;
begin
  select * into conn from private.calendar_connections where user_id = target_user;
  if not found then
    return;
  end if;
  perform private.queue_calendar_sync(target_user, 'appointment', a.id)
  from public.appointments a
  where a.org_id = conn.org_id and private.sees_appointment(target_user, conn.org_id, a.assigned_to)
    and a.status = 'scheduled' and a.starts_at >= now() - interval '1 day';
  if conn.sync_jobs then
    perform private.queue_calendar_sync(target_user, 'job', j.id)
    from public.jobs j
    where j.org_id = conn.org_id and j.scheduled_on is not null
      and coalesce(j.scheduled_end_on, j.scheduled_on) >= current_date - 7
      and j.archived_at is null and j.status in ('scheduled', 'active', 'completed');
  end if;
  -- Items already on the calendar are re-checked too (an option switched off removes them).
  perform private.queue_calendar_sync(target_user, l.source_kind, l.source_id)
  from private.calendar_event_links l where l.user_id = target_user;
end
$function$;

CREATE OR REPLACE FUNCTION private.broadcast_record_changes()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  companies uuid[];
  company uuid;
  topic_table text := coalesce(tg_argv[0], tg_table_name);
begin
  begin
    if tg_op = 'INSERT' then
      select array_agg(distinct org_id) into companies from new_rows;
    elsif tg_op = 'UPDATE' then
      select array_agg(distinct org_id) into companies
      from (select org_id from new_rows union select org_id from old_rows) changed;
    else
      select array_agg(distinct org_id) into companies from old_rows;
    end if;

    foreach company in array coalesce(companies, '{}') loop
      continue when company is null;
      perform realtime.send(
        jsonb_build_object('table', topic_table, 'op', tg_op),
        tg_op,
        'org:' || company || ':' || topic_table,
        true
      );
    end loop;
  exception when others then
    -- A missed live update must never block saving a lead or contact.
    raise warning 'Live update broadcast failed for %: %', topic_table, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.bulk_targets(company uuid, requested_records uuid[], requested_contacts uuid[])
 RETURNS TABLE(id uuid, job_id uuid, lead_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.id, null::uuid, l.id from public.leads l
  where l.org_id = company
    and (l.id = any(coalesce(requested_records, '{}'))
      or (l.contact_id = any(coalesce(requested_contacts, '{}')) and l.status not in ('won', 'cancelled', 'lost')))
  union
  select j.id, j.id, null::uuid from public.jobs j
  where j.org_id = company and j.id = any(coalesce(requested_records, '{}'))
$function$;

CREATE OR REPLACE FUNCTION private.calendar_sync_after_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  kind text := case tg_table_name when 'appointments' then 'appointment' else 'job' end;
  company uuid := new.org_id;
begin
  begin
    perform private.queue_calendar_sync(c.user_id, kind, new.id)
    from private.calendar_connections c
    where c.org_id = company and c.status <> 'disconnecting'
      and case kind
        -- Calendars that already hold it are re-checked below (a reassignment can remove it).
        when 'appointment' then c.sync_appointments
          and private.sees_appointment(c.user_id, company, (to_jsonb(new) ->> 'assigned_to')::uuid)
        else c.sync_jobs end;
    perform private.queue_calendar_sync(l.user_id, kind, new.id)
    from private.calendar_event_links l
    where l.source_kind = kind and l.source_id = new.id;
  exception when others then
    raise warning 'Calendar sync queue failed for %: %', new.id, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.call_preview(requested_direction text, requested_call jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when nullif(btrim(requested_call #>> '{voicemail,transcript}'), '') is not null
      then 'Voicemail: ' || left(btrim(requested_call #>> '{voicemail,transcript}'), 140)
    when jsonb_typeof(requested_call -> 'voicemail') = 'object' then 'Voicemail'
    when not coalesce((requested_call ->> 'answered')::boolean, false)
      then case requested_direction when 'inbound' then 'Missed call' else 'Call not answered' end
    else case requested_direction when 'inbound' then 'Incoming call' else 'Outgoing call' end
      || case
        when coalesce((requested_call ->> 'duration')::integer, 0) <= 0 then ''
        when (requested_call ->> 'duration')::integer < 60 then ' · ' || (requested_call ->> 'duration') || ' sec'
        else ' · ' || round((requested_call ->> 'duration')::integer / 60.0) || ' min' end
  end
$function$;

CREATE OR REPLACE FUNCTION private.change_order_for_manager(requested_id uuid)
 RETURNS change_orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result public.change_orders%rowtype;
begin
  select * into result from public.change_orders where id = requested_id for update;
  if not found then
    raise exception 'Change order not found.' using errcode = 'P0002';
  end if;
  perform private.require_open_job(result.job_id);
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.check_discount(discount_percent numeric, discount_cents bigint)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
begin
  if discount_percent is not null and discount_cents is not null then
    raise exception 'Choose a discount percent or amount, not both.' using errcode = '22023';
  end if;
  if discount_percent < 0 or discount_percent > 100 then
    raise exception 'A discount is between 0%% and 100%%.' using errcode = '22023';
  end if;
  if discount_cents < 0 then
    raise exception 'A discount can''t be negative.' using errcode = '22023';
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION private.chosen_package(packages jsonb, requested text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when requested = '__unselected__' and jsonb_array_length(coalesce(packages, '[]'::jsonb)) > 0
      then '__unselected__'
    else coalesce(
      (select p ->> 'id' from jsonb_array_elements(coalesce(packages, '[]'::jsonb)) p where p ->> 'id' = requested limit 1),
      coalesce(packages, '[]'::jsonb) -> 0 ->> 'id')
  end
$function$;

CREATE OR REPLACE FUNCTION private.clean_attachments(company uuid, requested jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  cleaned jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object(
      'url', a ->> 'url', 'name', left(nullif(btrim(a ->> 'name'), ''), 200),
      'contentType', left(nullif(btrim(a ->> 'contentType'), ''), 100))), '[]'::jsonb)
  into cleaned
  from jsonb_array_elements(case when jsonb_typeof(requested) = 'array' then requested else '[]'::jsonb end) a
  where a ->> 'url' like 'https://%/storage/v1/object/public/document-assets/' || company::text || '/%';
  if jsonb_array_length(cleaned) > 5 then
    raise exception 'Attach up to five photos.' using errcode = '22023';
  end if;
  return cleaned;
end
$function$;

CREATE OR REPLACE FUNCTION private.clean_booking_hours(raw jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  item jsonb;
  result jsonb := '[]'::jsonb;
  weekday integer;
  starts time;
  ends time;
begin
  if raw is null or jsonb_typeof(raw) <> 'array' or jsonb_array_length(raw) > 21 then
    raise exception 'Hours must be a list of days.' using errcode = '22023';
  end if;
  for item in select value from jsonb_array_elements(raw) loop
    begin
      weekday := (item ->> 'day')::integer;
      starts := (item ->> 'start')::time;
      ends := (item ->> 'end')::time;
    exception when others then
      raise exception 'Each day needs a start and an end time.' using errcode = '22023';
    end;
    if weekday is null or weekday not between 0 and 6 or starts is null or ends is null or starts >= ends then
      raise exception 'Each day must end after it starts.' using errcode = '22023';
    end if;
    result := result || jsonb_build_array(jsonb_build_object(
      'day', weekday, 'start', to_char(starts, 'HH24:MI'), 'end', to_char(ends, 'HH24:MI')));
  end loop;
  if exists (
    select 1
    from jsonb_array_elements(result) with ordinality a(item, n)
    join jsonb_array_elements(result) with ordinality b(item, m)
      on a.n < b.m and a.item ->> 'day' = b.item ->> 'day'
    where (a.item ->> 'start')::time < (b.item ->> 'end')::time
      and (b.item ->> 'start')::time < (a.item ->> 'end')::time) then
    raise exception 'Hours on the same day overlap.' using errcode = '22023';
  end if;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.clean_line_items(items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  item jsonb;
  quantity numeric;
  unit_price numeric;
  is_optional boolean;
  result jsonb := '[]'::jsonb;
begin
  if items is null then
    return result;
  end if;
  if jsonb_typeof(items) <> 'array' or jsonb_array_length(items) > 200 then
    raise exception 'A document holds up to 200 line items.' using errcode = '22023';
  end if;
  for item in select value from jsonb_array_elements(items) loop
    begin
      quantity := coalesce(nullif(item ->> 'quantity', '')::numeric, 1);
      unit_price := coalesce(nullif(item ->> 'unitPriceCents', '')::numeric, 0);
      is_optional := coalesce((item ->> 'optional')::boolean, false);
    exception when others then
      raise exception 'Check the quantity and price of each line item.' using errcode = '22023';
    end;
    if nullif(btrim(item ->> 'name'), '') is null or char_length(item ->> 'name') > 200 then
      raise exception 'Each line item needs a name of up to 200 characters.' using errcode = '22023';
    end if;
    if char_length(coalesce(item ->> 'description', '')) > 20000 then
      raise exception 'A line item''s description is too long.' using errcode = '22023';
    end if;
    if item ? 'taxRatePercent' and (jsonb_typeof(item -> 'taxRatePercent') <> 'number'
      or (item ->> 'taxRatePercent')::numeric < 0 or (item ->> 'taxRatePercent')::numeric > 100) then
      raise exception 'Check the tax rate of each line item.' using errcode = '22023';
    end if;
    if quantity < 0 or quantity > 100000 or abs(unit_price) > 100000000 then
      raise exception 'Check the quantity and price of each line item.' using errcode = '22023';
    end if;
    result := result || (jsonb_build_object(
      'id', coalesce(nullif(item ->> 'id', ''), gen_random_uuid()::text),
      'name', btrim(item ->> 'name'),
      'description', coalesce(item ->> 'description', ''),
      'quantity', round(quantity, 3),
      'unitPriceCents', round(unit_price)::bigint,
      'optional', is_optional,
      'selected', case when is_optional then coalesce((item ->> 'selected')::boolean, false) else true end)
      || case when item ? 'taxRatePercent' then jsonb_build_object('taxRatePercent', (item ->> 'taxRatePercent')::numeric) else '{}'::jsonb end);
  end loop;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.clean_packages(packages jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  entry jsonb;
  package_id text;
  result jsonb := '[]'::jsonb;
begin
  if packages is null or jsonb_typeof(packages) = 'null' then
    return result;
  end if;
  if jsonb_typeof(packages) <> 'array' or jsonb_array_length(packages) > 6 then
    raise exception 'A proposal offers up to 6 packages.' using errcode = '22023';
  end if;
  for entry in select value from jsonb_array_elements(packages) loop
    if jsonb_typeof(entry) <> 'object' or nullif(btrim(entry ->> 'name'), '') is null
      or char_length(btrim(entry ->> 'name')) > 80
      or char_length(coalesce(entry ->> 'description', '')) > 1000 then
      raise exception 'Each package needs a name of up to 80 characters.' using errcode = '22023';
    end if;
    package_id := coalesce(nullif(btrim(entry ->> 'id'), ''), gen_random_uuid()::text);
    if char_length(package_id) > 64 or result @> jsonb_build_array(jsonb_build_object('id', package_id)) then
      raise exception 'Each package needs its own id.' using errcode = '22023';
    end if;
    result := result || jsonb_build_array(jsonb_build_object(
      'id', package_id, 'name', btrim(entry ->> 'name'),
      'description', btrim(coalesce(entry ->> 'description', ''))));
  end loop;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.clean_preferred_times(requested jsonb, company_timezone text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  today date := (now() at time zone coalesce(company_timezone, 'America/Toronto'))::date;
  cleaned jsonb;
begin
  if requested is null or requested = 'null'::jsonb then
    return '[]'::jsonb;
  end if;
  if jsonb_typeof(requested) <> 'array' or jsonb_array_length(requested) > 3 then
    raise exception 'Choose up to 3 times.' using errcode = '22023';
  end if;
  if exists (
    select 1 from jsonb_array_elements(requested) t
    where jsonb_typeof(t) <> 'object'
      or coalesce(t ->> 'window', '') not in ('morning', 'afternoon', 'evening', 'anytime')
      or coalesce(t ->> 'date', '') !~ '^\d{4}-\d{2}-\d{2}$'
      or not pg_input_is_valid(t ->> 'date', 'date')
      or (t ->> 'date')::date not between today and today + 180) then
    raise exception 'Choose dates from today on.' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('date', day, 'window', slot) order by day,
      array_position(array['morning', 'afternoon', 'evening', 'anytime'], slot)), '[]'::jsonb)
  into cleaned
  from (select distinct t ->> 'date' as day, t ->> 'window' as slot from jsonb_array_elements(requested) t) picked;
  return cleaned;
end
$function$;

CREATE OR REPLACE FUNCTION private.clean_proposal_items(items jsonb, packages jsonb, chosen_package text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  cleaned jsonb := private.clean_line_items(items);
begin
  return (
    select coalesce(jsonb_agg(
      case when p.id is null then c.item
        else c.item || jsonb_build_object('packageId', p.id, 'optional', true,
          'selected', coalesce(p.id = chosen_package, false)) end
      order by c.position), '[]'::jsonb)
    from jsonb_array_elements(cleaned) with ordinality c(item, position)
    join jsonb_array_elements(coalesce(items, '[]'::jsonb)) with ordinality r(item, position)
      on r.position = c.position
    left join lateral (
      select pk ->> 'id' as id
      from jsonb_array_elements(coalesce(packages, '[]'::jsonb)) pk
      where pk ->> 'id' = r.item ->> 'packageId'
      limit 1) p on true);
end
$function$;

CREATE OR REPLACE FUNCTION private.company_document_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  new.org_id := coalesce(new.org_id, private.web_org_id());
  if split_part(new.storage_path, '/', 1) <> new.org_id::text then
    raise exception 'File is stored under another company.' using errcode = '42501';
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.conversation_for(company uuid, requested_contact uuid, requested_handle text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation uuid;
  stray public.conversations%rowtype;
begin
  if requested_contact is null then
    insert into public.conversations (org_id, handle) values (company, requested_handle)
    on conflict (org_id, handle) where contact_id is null do nothing;
    select id into conversation from public.conversations
    where org_id = company and contact_id is null and handle = requested_handle;
    return conversation;
  end if;

  insert into public.conversations (org_id, contact_id) values (company, requested_contact)
  on conflict (org_id, contact_id) where contact_id is not null do nothing;
  select id into conversation from public.conversations
  where org_id = company and contact_id = requested_contact;

  if requested_handle is not null then
    select * into stray from public.conversations
    where org_id = company and contact_id is null and handle = requested_handle
    for update;
    if found then
      update public.conversation_messages set conversation_id = conversation where conversation_id = stray.id;
      update public.outbound_messages set conversation_id = conversation where conversation_id = stray.id;
      update public.conversations c set
        is_unread = c.is_unread or stray.is_unread,
        last_message_at = greatest(c.last_message_at, stray.last_message_at),
        last_message_preview = case when stray.last_message_at > coalesce(c.last_message_at, '-infinity')
          then stray.last_message_preview else c.last_message_preview end,
        last_message_channel = case when stray.last_message_at > coalesce(c.last_message_at, '-infinity')
          then stray.last_message_channel else c.last_message_channel end,
        last_message_direction = case when stray.last_message_at > coalesce(c.last_message_at, '-infinity')
          then stray.last_message_direction else c.last_message_direction end
      where c.id = conversation;
      -- Preserve the workflow card and its history when a sender becomes a contact.
      update public.workflow_cards set conversation_id = conversation
      where conversation_id = stray.id and org_id = company
        and not exists (select 1 from public.workflow_cards w where w.conversation_id = conversation);
      -- If both conversations already have cards, keep the older reference rather
      -- than orphaning or deleting its workflow history.
      if not exists (select 1 from public.workflow_cards where conversation_id = stray.id) then
        delete from public.conversations where id = stray.id;
      end if;
    end if;
  end if;
  return conversation;
end
$function$;

CREATE OR REPLACE FUNCTION private.convert_lead_to_job__unscoped(requested_lead_id uuid, requested_quote_id uuid, requested_name text DEFAULT NULL::text, requested_scheduled_on date DEFAULT NULL::date)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_lead public.leads%rowtype;
  source_quote public.quotes%rowtype;
  source_contact public.contacts%rowtype;
  result public.jobs%rowtype;
begin
  if not private.is_manager() then
    raise exception 'Manager access required' using errcode = '42501';
  end if;

  select * into source_lead
  from public.leads lead
  where lead.id = requested_lead_id
  for update;
  if not found then raise exception 'Lead not found'; end if;

  select * into source_quote
  from public.quotes quote
  where quote.id = requested_quote_id
    and quote.lead_id = requested_lead_id
  for update;
  if not found then raise exception 'Quote does not belong to the lead'; end if;

  select * into source_contact
  from public.contacts contact
  where contact.id = source_lead.contact_id;

  -- Prefer the quote-less job created by the first field clock-in.
  select * into result
  from public.jobs job
  where job.lead_id = source_lead.id
    and job.accepted_quote_id is null
    and job.status in ('scheduled', 'active')
  order by (job.status = 'active') desc, job.created_at asc
  limit 1
  for update;

  if found then
    update public.jobs job
    set
      accepted_quote_id = source_quote.id,
      name = coalesce(
        nullif(btrim(requested_name), ''),
        nullif(btrim(source_quote.name), ''),
        nullif(btrim(source_contact.name), ''),
        job.name
      ),
      contract_amount_cents = source_quote.amount_cents,
      scheduled_on = coalesce(requested_scheduled_on, job.scheduled_on),
      status = case
        when job.status = 'active' then 'active'
        when requested_scheduled_on is null then 'active'
        else 'scheduled'
      end,
      metadata = coalesce(job.metadata, '{}'::jsonb) || jsonb_build_object(
        'converted_by', auth.uid(),
        'converted_from_prequote_job', true
      ),
      updated_at = now()
    where job.id = result.id
    returning * into result;
  else
    insert into public.jobs (
      id, contact_id, lead_id, accepted_quote_id, name, status,
      contract_amount_cents, address_line_1, city, province, postal_code,
      formatted_address, scheduled_on, is_feed_visible, source,
      metadata, created_at, updated_at
    ) values (
      extensions.gen_random_uuid(),
      source_lead.contact_id,
      source_lead.id,
      source_quote.id,
      coalesce(nullif(btrim(requested_name), ''), source_quote.name, source_contact.name),
      case when requested_scheduled_on is null then 'active' else 'scheduled' end,
      source_quote.amount_cents,
      source_lead.address,
      source_lead.city,
      source_lead.province,
      source_lead.postal_code,
      source_lead.address,
      requested_scheduled_on,
      true,
      'app',
      jsonb_build_object('converted_by', auth.uid()),
      now(),
      now()
    )
    on conflict (accepted_quote_id) do update set
      name = coalesce(nullif(btrim(requested_name), ''), public.jobs.name),
      contract_amount_cents = excluded.contract_amount_cents,
      scheduled_on = coalesce(requested_scheduled_on, public.jobs.scheduled_on),
      status = case
        when requested_scheduled_on is not null and public.jobs.status = 'active' then 'scheduled'
        else public.jobs.status
      end,
      updated_at = now()
    returning * into result;
  end if;

  update public.quotes quote
  set status = 'accepted',
      accepted_at = coalesce(quote.accepted_at, now()),
      updated_at = now()
  where quote.id = source_quote.id;

  update public.leads lead
  set status = 'won', updated_at = now()
  where lead.id = source_lead.id;

  perform private.ensure_default_job_budget(result.id, result.contract_amount_cents);
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION private.create_customer_contact__unscoped(request_id uuid, contact_name text, contact_email text DEFAULT NULL::text, contact_phone text DEFAULT NULL::text, contact_address text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare existing public.contacts; email_value text := nullif(lower(btrim(contact_email)), ''); phone_value text := nullif(btrim(contact_phone), '');
begin
 if not private.is_manager() then raise exception 'Admin or manager access required' using errcode='42501'; end if;
 if request_id is null or nullif(btrim(contact_name),'') is null or length(btrim(contact_name))>160 then raise exception 'Enter a name of 160 characters or fewer'; end if;
 if length(email_value)>320 or (email_value is not null and email_value !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$') then raise exception 'Enter a valid email address'; end if;
 if length(phone_value)>60 or length(btrim(contact_address))>500 then raise exception 'Phone or address is too long'; end if;
 insert into public.contacts(id,kind,name,email,phone,normalized_email,normalized_phone,metadata)
 values(request_id,'customer',btrim(contact_name),email_value,phone_value,email_value,nullif(regexp_replace(phone_value,'[^0-9]','','g'),''),jsonb_build_object('source','manual','created_by',auth.uid(),'address',nullif(btrim(contact_address),'')))
 on conflict(id) do nothing;
 select * into existing from public.contacts where id=request_id;
 if existing.kind<>'customer' or existing.metadata->>'source' is distinct from 'manual' or existing.metadata->>'created_by' is distinct from auth.uid()::text then raise exception 'Contact request conflict'; end if;
 return request_id;
end $function$;

CREATE OR REPLACE FUNCTION private.create_job_from_proposal(requested_quote uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_quote public.quotes%rowtype;
  source_lead public.leads%rowtype;
  customer_name text;
  job_id uuid;
begin
  select * into source_quote from public.quotes where id = requested_quote;
  select * into source_lead from public.leads where id = source_quote.lead_id for update;
  select id into job_id from public.jobs where accepted_quote_id = requested_quote;
  if job_id is not null then
    return job_id;
  end if;
  select nullif(btrim(name), '') into customer_name from public.contacts where id = source_lead.contact_id;

  select id into job_id from public.jobs
  where lead_id = source_lead.id and accepted_quote_id is null and status in ('scheduled', 'active')
  order by (status = 'active') desc, created_at
  limit 1 for update;

  if job_id is not null then
    update public.jobs set accepted_quote_id = requested_quote,
      contract_amount_cents = source_quote.amount_cents, updated_at = now()
    where id = job_id;
  else
    job_id := gen_random_uuid();
    insert into public.jobs (
      id, contact_id, lead_id, accepted_quote_id, name, status, contract_amount_cents,
      address_line_1, city, province, postal_code, formatted_address, source, metadata)
    values (
      job_id, source_lead.contact_id, source_lead.id, requested_quote,
      coalesce(customer_name, source_quote.name), 'scheduled', source_quote.amount_cents,
      source_lead.address, source_lead.city, source_lead.province, source_lead.postal_code,
      source_lead.address, 'proposal', jsonb_build_object('accepted_quote_id', requested_quote));
  end if;

  update public.leads set status = 'won', updated_at = now() where id = source_lead.id;
  perform private.ensure_default_job_budget(job_id, source_quote.amount_cents);
  return job_id;
end
$function$;

CREATE OR REPLACE FUNCTION private.create_workspace_project(requested_id uuid, requested_name text, requested_contact uuid, requested_address text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target_org uuid := coalesce(
    (select org_id from public.contacts where id = requested_contact),
    private.acting_org_id());
begin
  if auth.uid() is not null and not private.is_org_manager(target_org) then
    raise exception 'Only active managers can create projects.' using errcode = '42501';
  end if;
  if exists (select 1 from public.jobs where id = requested_id and org_id <> target_org) then
    raise exception 'Records can only link within one company.' using errcode = '42501';
  end if;
  perform private.set_acting_org(target_org);
  return private.create_workspace_project__unscoped(
    requested_id, requested_name, requested_contact, requested_address);
end
$function$;

CREATE OR REPLACE FUNCTION private.create_workspace_project__unscoped(requested_id uuid, requested_name text, requested_contact uuid, requested_address text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not private.is_manager() then raise exception 'Only active managers can create projects.' using errcode='42501'; end if;
 if requested_id is null or nullif(btrim(requested_name),'') is null or length(requested_name)>200 or length(requested_address)>500 then raise exception 'Enter a project name and address.'; end if;
 if not exists(select 1 from public.contacts where id=requested_contact and nullif(btrim(name),'') is not null) then raise exception 'A contact is required.'; end if;
 if exists(select 1 from public.jobs where id=requested_id) then
  if not exists(select 1 from public.jobs where id=requested_id and source='serviceflow_workspace' and metadata->>'created_by'=auth.uid()::text) then raise exception 'Project ID already exists.'; end if;
  return requested_id;
 end if;
 insert into public.jobs(id,contact_id,name,status,source,formatted_address,metadata)
 values(requested_id,requested_contact,btrim(requested_name),'scheduled','serviceflow_workspace',nullif(btrim(requested_address),''),jsonb_build_object('created_by',auth.uid()));
 return requested_id;
end $function$;

CREATE OR REPLACE FUNCTION private.current_pipeline_stage(target_record uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(
    (select ps.id from public.pipeline_placements pp
     join public.pipeline_stages ps on ps.id = pp.stage_id
     where pp.record_id = target_record and ps.record_status = x.status),
    private.derived_pipeline_stage(x.org_id, x.pipeline, x.status, x.raw_stage, x.prefer_last))
  from (
    select l.org_id, 'sales' as pipeline, l.status, l.pipeline_stage_raw as raw_stage,
      l.status = 'lost' and exists (
        select 1 from public.quotes q where q.lead_id = l.id and q.status <> 'superseded') as prefer_last
    from public.leads l
    where l.id = target_record and l.status not in ('won', 'cancelled')
    union all
    select j.org_id, 'jobs', j.status, null,
      j.status = 'completed' or (j.status = 'scheduled' and j.scheduled_on is not null)
    from public.jobs j
    where j.id = target_record and j.status in ('scheduled', 'active', 'completed')
      and j.archived_at is null and j.is_feed_visible is not false
  ) x
$function$;

CREATE OR REPLACE FUNCTION private.derived_pipeline_stage(company uuid, requested_pipeline text, record_status text, raw_stage text, prefer_last boolean)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select s.id
  from public.pipeline_stages s
  where s.org_id = company and s.pipeline = requested_pipeline and s.record_status = $3
  order by lower(s.name) = lower(btrim(coalesce(raw_stage, ''))) desc,
    case when prefer_last then -s.position else s.position end
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.describe_preferred_times(times jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select string_agg(to_char((t ->> 'date')::date, 'Dy Mon FMDD') || ' '
      || case t ->> 'window' when 'anytime' then 'any time' else t ->> 'window' end, '; ' order by n)
  from jsonb_array_elements(coalesce(times, '[]'::jsonb)) with ordinality as x(t, n)
$function$;

CREATE OR REPLACE FUNCTION private.document_asset_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  new.org_id := case new.document_kind
    when 'proposal' then (select org_id from public.quotes where id = new.document_id)
    when 'change_order' then (select org_id from public.change_orders where id = new.document_id)
    else (select org_id from public.invoices where id = new.document_id) end;
  if new.org_id is null then
    raise exception 'Document not found.' using errcode = 'P0002';
  end if;
  if split_part(new.storage_path, '/', 1) <> new.org_id::text then
    raise exception 'File is stored under another company.' using errcode = '42501';
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.document_portal_token(requested_contact uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := (select org_id from public.contacts where id = requested_contact and kind = 'customer');
begin
  if company is null then
    return null;
  end if;
  insert into public.customer_portals (contact_id, org_id, token, created_by)
  values (requested_contact, company, private.new_public_token(), null)
  on conflict (contact_id) do nothing;
  return (select token from public.customer_portals where contact_id = requested_contact);
end
$function$;

CREATE OR REPLACE FUNCTION private.draft_deposit_invoice(requested_quote uuid, requested_job uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_quote public.quotes%rowtype;
  amount bigint;
begin
  select * into source_quote from public.quotes where id = requested_quote;
  amount := coalesce(source_quote.deposit_cents,
    round(source_quote.amount_cents * coalesce(source_quote.deposit_percent, 0) / 100)::bigint);
  if amount <= 0 or exists (select 1 from public.invoices where source_quote_id = requested_quote) then
    return;
  end if;
  insert into public.invoices (
    org_id, job_id, number, name, kind, line_items, tax_rate_percent, amount_cents, tax_cents,
    issued_on, due_on, source_quote_id)
  values (
    source_quote.org_id, requested_job, private.next_invoice_number(source_quote.org_id), 'Deposit',
    'deposit',
    jsonb_build_array(jsonb_build_object(
      'id', gen_random_uuid()::text, 'name', 'Deposit',
      'description', format('Deposit for %s (tax included)', source_quote.name),
      'quantity', 1, 'unitPriceCents', amount, 'optional', false, 'selected', true)),
    0, amount, 0, current_date, current_date, requested_quote);
end
$function$;

CREATE OR REPLACE FUNCTION private.duplicate_project_media__unscoped(requested_media uuid, requested_copy uuid, requested_project uuid, expected_key text, requested_attempt uuid, commit_copy boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  original public.job_media%rowtype;
  existing public.job_media%rowtype;
  target_key text;
  extension text;
  plan jsonb;
begin
  if auth.uid() is null or not private.is_manager() then
    raise exception 'Only active managers can duplicate media.' using errcode = '42501';
  end if;
  if requested_copy is null or requested_copy = requested_media or requested_project is null or requested_attempt is null then
    raise exception 'Invalid duplicate request.' using errcode = '22023';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(requested_copy::text, 0));
  select * into existing from public.job_media where id = requested_copy;
  if found then
    if existing.source_metadata->>'duplicated_from' = requested_media::text
      and existing.source_metadata->>'duplicated_by' = auth.uid()::text then
      return jsonb_build_object('already_copied', true, 'id', existing.id);
    end if;
    raise exception 'Duplicate request was already used.' using errcode = 'PT409';
  end if;
  insert into public.project_workspace(project_id,job_id,lead_id)
    select id, case when kind='job' then id end, case when kind='lead' then id end
    from public.project_directory where id=requested_project
    on conflict(project_id) do nothing;
  perform 1 from public.project_workspace where project_id=requested_project and trashed_at is null for update;
  if not found then raise exception 'Restore the project before duplicating photos.' using errcode='22023'; end if;
  select * into original from public.job_media where id=requested_media for update;
  if not found then raise exception 'Photo not found.' using errcode='P0002'; end if;
  if coalesce(original.job_id, original.lead_id) is distinct from requested_project
    or original.object_key is distinct from expected_key then
    raise exception 'Photo changed. Refresh before duplicating it.' using errcode='PT409';
  end if;
  if original.media_type <> 'image' or original.source_metadata->>'photo_trashed_at' is not null then
    raise exception 'Choose an available photo.' using errcode='22023';
  end if;
  extension := case original.mime_type when 'image/jpeg' then 'jpg' when 'image/png' then 'png'
    when 'image/webp' then 'webp' when 'image/heic' then 'heic' when 'image/heif' then 'heif' end;
  if extension is null then raise exception 'Unsupported image type.' using errcode='22023'; end if;
  target_key := case when original.job_id is not null then 'jobs/' else 'leads/' end
    || requested_project::text || '/' || requested_copy::text || '~' || requested_attempt::text || '.' || extension;
  plan := jsonb_build_object('already_copied',false,'id',requested_copy,
    'source_key',original.object_key,'target_key',target_key,
    'byte_size',original.byte_size,'mime_type',original.mime_type,'media_type','image');
  if commit_copy then
    insert into public.job_media(id,job_id,lead_id,object_key,media_type,mime_type,original_filename,
      byte_size,width,height,captured_at,uploaded_by,source_provider,source_metadata)
    values(requested_copy,original.job_id,original.lead_id,target_key,'image',original.mime_type,original.original_filename,
      original.byte_size,original.width,original.height,original.captured_at,original.uploaded_by,'app',
      (original.source_metadata - array['photo_move_revision','photo_move_source','photo_moved_by','photo_moved_at'])
      || jsonb_build_object('duplicated_from',original.id,'duplicated_by',auth.uid(),'duplicated_at',clock_timestamp()));
  end if;
  return plan;
end;
$function$;

CREATE OR REPLACE FUNCTION private.e164(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when d ~ '^[0-9]{10}$' then '+1' || d
    when d ~ '^1[0-9]{10}$' then '+' || d
    when btrim(value) like '+%' and length(d) between 8 and 15 then '+' || d
    else nullif(d, '') end
  from (select regexp_replace(coalesce(value, ''), '\D', '', 'g') as d) x
$function$;

CREATE OR REPLACE FUNCTION private.edit_photo_details(requested_project_id uuid, requested_media_id uuid, expected_revision text, requested_revision uuid, requested_description text, requested_tags text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(coalesce(
    (select org_id from public.job_media where id = requested_media_id),
    private.org_of_project(requested_project_id)));
  return private.edit_photo_details__unscoped(
    requested_project_id, requested_media_id, expected_revision,
    requested_revision, requested_description, requested_tags);
end
$function$;

CREATE OR REPLACE FUNCTION private.edit_photo_details__unscoped(requested_project_id uuid, requested_media_id uuid, expected_revision text, requested_revision uuid, requested_description text, requested_tags text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  media public.job_media%rowtype;
  clean_description text := btrim(coalesce(requested_description, ''));
  clean_tags text[];
  current_revision text;
begin
  if auth.uid() is null or not private.acting_member() then
    raise exception 'Only active members can edit photo details.' using errcode = '42501';
  end if;
  if requested_revision is null or length(clean_description) > 10000
     or coalesce(cardinality(requested_tags), 0) > 30
     or exists (select 1 from unnest(requested_tags) t where length(btrim(t)) > 60) then
    raise exception 'Invalid photo details.' using errcode = '22023';
  end if;
  select coalesce(array_agg(tag order by tag), array[]::text[]) into clean_tags
  from (select distinct btrim(t) as tag from unnest(requested_tags) t
        where nullif(btrim(t), '') is not null) tags;

  select * into media from public.job_media
  where id = requested_media_id
    and (job_id = requested_project_id or lead_id = requested_project_id)
  for update;
  if not found then
    raise exception 'Photo not found.' using errcode = 'P0002';
  end if;
  if not private.is_manager() and media.uploaded_by is distinct from auth.uid() then
    raise exception 'Only managers can edit photos taken by someone else.' using errcode = '42501';
  end if;
  current_revision := media.source_metadata->>'photo_revision';
  -- A retry after a lost response may return the committed result, but may
  -- never reuse a revision to silently submit different content.
  if current_revision = requested_revision::text
     and media.source_metadata->>'description' = clean_description
     and media.source_metadata->'tags' = to_jsonb(clean_tags) then
    return media.source_metadata;
  end if;
  if current_revision is distinct from expected_revision
     or current_revision = requested_revision::text then
    raise exception 'Photo changed elsewhere. Reload before saving.' using errcode = 'PT409';
  end if;
  update public.job_media set
    source_metadata = source_metadata || jsonb_build_object(
      'description', clean_description, 'tags', clean_tags,
      'photo_revision', requested_revision,
      'photo_edited_by', auth.uid(), 'photo_edited_at', clock_timestamp()),
    updated_at = clock_timestamp()
  where id = media.id returning source_metadata into media.source_metadata;
  return media.source_metadata;
end;
$function$;

CREATE OR REPLACE FUNCTION private.edit_team_profile__unscoped(requested_user uuid, requested_name text, requested_phone text, requested_job_title text, expected_updated_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor public.employees%rowtype;
  target public.employees%rowtype;
begin
  perform pg_catalog.pg_advisory_xact_lock(917263541);
  select * into actor from public.employees where id=auth.uid();
  if not found or coalesce(private.org_role(private.acting_org_id()) not in ('owner', 'admin'), true) then
    raise exception 'Admin access required.' using errcode='42501';
  end if;
  if nullif(btrim(requested_name),'') is null or length(btrim(requested_name))>120
    or length(coalesce(requested_phone,''))>60 or length(coalesce(requested_job_title,''))>120 then
    raise exception 'Check the profile fields.' using errcode='22023';
  end if;
  select * into target from public.employees where id=requested_user for update;
  if not found then raise exception 'User not found.' using errcode='P0002'; end if;
  if target.updated_at is distinct from expected_updated_at then
    raise exception 'This profile changed. Close and reopen it before saving.' using errcode='PT409';
  end if;
  update public.employees set full_name=btrim(requested_name),phone=nullif(btrim(requested_phone),''),
    job_title=nullif(btrim(requested_job_title),''),updated_at=clock_timestamp()
    where id=requested_user returning * into target;
  return jsonb_build_object('id',target.id,'full_name',target.full_name,'phone',target.phone,
    'job_title',target.job_title,'updated_at',target.updated_at);
end;
$function$;

CREATE OR REPLACE FUNCTION private.ensure_default_job_budget(requested_job_id uuid, requested_amount_cents bigint DEFAULT NULL::bigint)
 RETURNS job_budgets
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_job public.jobs%rowtype;
  current_budget public.job_budgets%rowtype;
  published_budget public.job_budgets%rowtype;
  result public.job_budgets%rowtype;
  effective_amount_cents bigint;
  allocation_percent numeric := 37;
  planning_hourly_rate_cents integer := 3000;
  cost_target_percent numeric := 40;
  derived_minutes integer;
  next_version integer;
begin
  select * into source_job
  from public.jobs job
  where job.id = requested_job_id
  for update;

  if not found then
    raise exception 'Job not found';
  end if;

  select * into current_budget
  from public.job_budgets budget
  where budget.job_id = requested_job_id
    and budget.source in ('manual', 'project_budget')
    and budget.status in ('active', 'closed')
  order by
    (budget.status = 'active') desc,
    (budget.source = 'manual') desc,
    budget.version desc,
    budget.updated_at desc,
    budget.id
  limit 1
  for update;

  if found then
    if current_budget.budget_minutes is not null
      and current_budget.metadata ->> 'budget_minutes_source' is distinct from 'formula' then
      return current_budget;
    end if;

    effective_amount_cents := coalesce(
      requested_amount_cents,
      current_budget.amount_including_tax_cents,
      source_job.contract_amount_cents
    );
  else
    -- A published calculator budget is already explicit. Do not create a
    -- competing formula budget when it is the only configured hour budget.
    select * into published_budget
    from public.job_budgets budget
    where budget.job_id = requested_job_id
      and budget.source = 'published_labour_budget'
      and budget.status in ('active', 'closed')
      and budget.budget_minutes is not null
    order by
      (budget.status = 'active') desc,
      budget.version desc,
      budget.updated_at desc,
      budget.id
    limit 1
    for update;

    if found then
      return published_budget;
    end if;

    effective_amount_cents := coalesce(
      requested_amount_cents,
      source_job.contract_amount_cents
    );
  end if;

  if effective_amount_cents is null or effective_amount_cents <= 0 then
    return null;
  end if;

  select s.allocation_percent, s.planning_hourly_rate_cents, s.cost_target_percent
  into allocation_percent, planning_hourly_rate_cents, cost_target_percent
  from private.labour_budget_settings(source_job.org_id) s;

  -- A budget keeps the rate and percent it was created with.
  if current_budget.id is not null then
    allocation_percent := coalesce(
      nullif(current_budget.metadata ->> 'formula_allocation_percent', '')::numeric,
      allocation_percent);
    planning_hourly_rate_cents := coalesce(
      nullif(current_budget.metadata ->> 'formula_hourly_rate_cents', '')::integer,
      current_budget.hourly_rate_cents,
      planning_hourly_rate_cents);
  end if;

  allocation_percent := coalesce(allocation_percent, 37);
  planning_hourly_rate_cents := coalesce(planning_hourly_rate_cents, 3000);

  if planning_hourly_rate_cents <= 0 then
    raise exception 'The labour planning hourly rate must be greater than zero';
  end if;

  derived_minutes := round(
    effective_amount_cents::numeric
    * allocation_percent / 100
    * 60 / planning_hourly_rate_cents
  )::integer;

  if current_budget.id is not null then
    update public.job_budgets budget
    set
      budget_minutes = derived_minutes,
      calculated_minutes = derived_minutes,
      hourly_rate_cents = planning_hourly_rate_cents,
      amount_including_tax_cents = effective_amount_cents,
      metadata = coalesce(budget.metadata, '{}'::jsonb) || jsonb_build_object(
        'budget_minutes_source', 'formula',
        'formula_allocation_percent', allocation_percent,
        'formula_hourly_rate_cents', planning_hourly_rate_cents,
        'formula_amount_cents', effective_amount_cents,
        'formula_updated_at', now()
      ),
      updated_at = now()
    where budget.id = current_budget.id
    returning * into result;

    return result;
  end if;

  select coalesce(max(budget.version), 0) + 1
  into next_version
  from public.job_budgets budget
  where budget.job_id = requested_job_id;

  insert into public.job_budgets (
    id, job_id, quote_id, version, status, budget_minutes,
    calculated_minutes, hourly_rate_cents, amount_including_tax_cents,
    labour_allocation_percent, source, metadata, created_at, updated_at
  ) values (
    extensions.gen_random_uuid(),
    source_job.id,
    source_job.accepted_quote_id,
    next_version,
    case
      when source_job.status in ('completed', 'cancelled', 'archived') then 'closed'
      else 'active'
    end,
    derived_minutes,
    derived_minutes,
    planning_hourly_rate_cents,
    effective_amount_cents,
    cost_target_percent,
    'project_budget',
    jsonb_build_object(
      'cost_target_percent', cost_target_percent,
      'budget_minutes_source', 'formula',
      'formula_allocation_percent', allocation_percent,
      'formula_hourly_rate_cents', planning_hourly_rate_cents,
      'formula_amount_cents', effective_amount_cents,
      'formula_updated_at', now()
    ),
    now(),
    now()
  )
  returning * into result;

  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.ensure_lead_clock_in_job__unscoped(requested_lead_id uuid)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor_id uuid := auth.uid();
  source_lead public.leads%rowtype;
  source_contact public.contacts%rowtype;
  result public.jobs%rowtype;
begin
  if actor_id is null or not private.acting_member() then
    raise exception 'Active employee profile required' using errcode = '42501';
  end if;

  if requested_lead_id is null then
    raise exception 'Lead id is required' using errcode = '22023';
  end if;

  -- Lock the lead so two nearly simultaneous clock-ins cannot create two jobs.
  select * into source_lead
  from public.leads lead
  where lead.id = requested_lead_id
  for update;
  if not found then
    raise exception 'Lead not found' using errcode = 'P0002';
  end if;

  -- A stale lead search result may already have been converted. Reuse its
  -- operational job instead of creating another project.
  select * into result
  from public.jobs job
  where job.lead_id = source_lead.id
    and job.status in ('scheduled', 'active')
  order by
    (job.accepted_quote_id is not null) desc,
    (job.status = 'active') desc,
    job.created_at asc
  limit 1
  for update;
  if found then
    return result;
  end if;

  select * into source_contact
  from public.contacts contact
  where contact.id = source_lead.contact_id;

  insert into public.jobs (
    id,
    contact_id,
    lead_id,
    accepted_quote_id,
    name,
    status,
    contract_amount_cents,
    address_line_1,
    city,
    province,
    postal_code,
    formatted_address,
    started_on,
    is_feed_visible,
    source,
    metadata,
    created_at,
    updated_at
  ) values (
    extensions.gen_random_uuid(),
    source_lead.contact_id,
    source_lead.id,
    null,
    coalesce(nullif(btrim(source_contact.name), ''), 'Project'),
    'active',
    0,
    source_lead.address,
    source_lead.city,
    source_lead.province,
    source_lead.postal_code,
    source_lead.address,
    current_date,
    true,
    'app',
    jsonb_build_object(
      'created_from', 'lead_clock_in',
      'created_by', actor_id
    ),
    now(),
    now()
  )
  returning * into result;

  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION private.ensure_my_profile(legacy_role text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := auth.uid();
  account auth.users%rowtype;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  if exists (select 1 from public.employees where id = me) then
    return;
  end if;
  select * into account from auth.users where id = me;
  insert into public.employees (id, email, full_name, role, is_active)
  values (
    me,
    account.email,
    coalesce(
      nullif(btrim(account.raw_user_meta_data ->> 'full_name'), ''),
      nullif(split_part(coalesce(account.email, ''), '@', 1), ''),
      'New member'),
    legacy_role,
    true);
end
$function$;

CREATE OR REPLACE FUNCTION private.fill_message_on_claim()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  text_in text := coalesce(new.subject, '') || coalesce(new.body, '');
  vals jsonb;
begin
  if strpos(text_in, '{{') = 0 then
    return new;
  end if;
  begin
    vals := private.placeholder_values(new.record_id, new.org_id, new.contact_id, null,
      strpos(text_in, '{{portal_link}}') > 0);
    new.subject := left(private.render_placeholders(new.subject, vals), 200);
    new.body := left(private.render_placeholders(new.body, vals), 10000);
  exception when others then
    raise warning 'Placeholder fill failed for message %: %', new.id, sqlerrm;
  end;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.fill_placeholders(template text, customer text, company text, company_phone text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select replace(replace(replace(replace(replace(replace(template,
    '{{first_name}}', coalesce(nullif(split_part(btrim(coalesce(customer, '')), ' ', 1), ''), 'there')),
    '{{last_name}}', btrim(regexp_replace(btrim(coalesce(customer, '')), '^\S+\s*', ''))),
    '{{full_name}}', btrim(coalesce(customer, ''))),
    '{{name}}', btrim(coalesce(customer, ''))),
    '{{company}}', coalesce(company, '')),
    '{{company_phone}}', coalesce(company_phone, ''))
$function$;

CREATE OR REPLACE FUNCTION private.fill_schedule_placeholders(template text, starts timestamp with time zone, ends timestamp with time zone, appointment_kind text, zone text, rescheduled boolean)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select replace(replace(replace(replace(replace(template,
    '{{date}}', to_char(starts at time zone zone, 'FMDay, FMMonth FMDD')),
    '{{time}}', to_char(starts at time zone zone, 'FMHH12:MI AM')),
    '{{end_date}}', to_char(ends at time zone zone, 'FMDay, FMMonth FMDD')),
    '{{appointment_type}}', case appointment_kind
      when 'estimate' then 'estimate' when 'walkthrough' then 'walkthrough'
      when 'punch_out' then 'punch-out' when 'quality_control' then 'quality check'
      else 'appointment' end),
    '{{scheduled_or_rescheduled}}', case when rescheduled then 'rescheduled' else 'scheduled' end)
$function$;

CREATE OR REPLACE FUNCTION private.get_photo_trash(requested_project_id uuid, requested_media_id uuid)
 RETURNS SETOF job_media
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(coalesce(
    (select org_id from public.job_media where id = requested_media_id),
    private.org_of_project(requested_project_id)));
  return query select * from private.get_photo_trash__unscoped(requested_project_id, requested_media_id);
end
$function$;

CREATE OR REPLACE FUNCTION private.get_photo_trash__unscoped(requested_project_id uuid, requested_media_id uuid)
 RETURNS SETOF job_media
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if auth.uid() is null or not private.is_manager() then
    raise exception 'Only active managers can view trash.' using errcode='42501';
  end if;
  if requested_project_id is null and requested_media_id is null then
    raise exception 'Choose a project or photo.' using errcode='22023';
  end if;
  return query select * from public.job_media m
  where m.source_metadata->>'photo_trashed_at' is not null
    and (requested_project_id is null or m.job_id=requested_project_id or m.lead_id=requested_project_id)
    and (requested_media_id is null or m.id=requested_media_id)
  order by m.source_metadata->>'photo_trashed_at' desc,m.id;
end;
$function$;

CREATE OR REPLACE FUNCTION private.home_org_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.org_id
  from public.org_members m
  join public.organizations o on o.id = m.org_id
  where m.user_id = auth.uid() and m.is_active and o.status = 'active'
  order by m.created_at, m.org_id
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.inherit_org_id()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  parent_org uuid;
begin
  case tg_table_name
    when 'leads' then
      select org_id into parent_org from public.contacts where id = new.contact_id;
    when 'quotes' then
      select org_id into parent_org from public.leads where id = new.lead_id;
    when 'jobs' then
      parent_org := coalesce(
        (select org_id from public.leads where id = new.lead_id),
        (select org_id from public.contacts where id = new.contact_id));
    when 'job_budgets', 'job_tasks', 'job_assignments', 'job_issues', 'time_entries' then
      select org_id into parent_org from public.jobs where id = new.job_id;
    when 'job_media' then
      parent_org := coalesce(
        (select org_id from public.jobs where id = new.job_id),
        (select org_id from public.leads where id = new.lead_id));
    when 'time_entry_events', 'location_alerts' then
      select org_id into parent_org from public.time_entries where id = new.time_entry_id;
    when 'employee_location_points', 'employee_tracking_status' then
      parent_org := coalesce(
        (select org_id from public.time_entries where id = new.time_entry_id),
        (select org_id from public.jobs where id = new.job_id));
    when 'project_workspace' then
      parent_org := coalesce(
        (select org_id from public.jobs where id = coalesce(new.job_id, new.project_id)),
        (select org_id from public.leads where id = coalesce(new.lead_id, new.project_id)));
    when 'project_label_links' then
      parent_org := private.org_of_project(new.project_id);
      if exists (select 1 from public.project_labels where id = new.label_id and org_id <> parent_org) then
        raise exception 'Labels belong to one company.' using errcode = '42501';
      end if;
    when 'photo_annotation_history' then
      select org_id into parent_org from public.job_media where id = new.media_id;
  end case;

  if parent_org is null or parent_org = new.org_id then
    return new;
  end if;
  -- One row per employee that follows whichever shift is current.
  if tg_table_name = 'employee_tracking_status' then
    new.org_id := parent_org;
    return new;
  end if;
  -- Server-side writers adopt the parent's company; signed-in writers whose
  -- company differs from the parent's are refused.
  if tg_op = 'INSERT' and auth.uid() is null then
    new.org_id := parent_org;
    return new;
  end if;
  raise exception 'Records can only link within one company.' using errcode = '42501';
end
$function$;

CREATE OR REPLACE FUNCTION private.invite_code_hash(code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select encode(extensions.digest(private.normalize_invite_code(code), 'sha256'), 'hex')
$function$;

CREATE OR REPLACE FUNCTION private.invoice_for_manager(requested_id uuid)
 RETURNS invoices
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result public.invoices%rowtype;
begin
  select * into result from public.invoices where id = requested_id for update;
  if not found then
    raise exception 'Invoice not found.' using errcode = 'P0002';
  end if;
  perform private.require_open_job(result.job_id);
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.invoice_state(stored_status text, amount bigint, paid bigint, due date)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case
    when stored_status in ('void', 'draft') then stored_status
    when paid >= amount then 'paid'
    when due is not null and due < current_date then 'late'
    when paid > 0 then 'partial'
    else 'open'
  end
$function$;

CREATE OR REPLACE FUNCTION private.is_manager()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case
    when nullif(current_setting('serviceflow.org_id', true), '') is not null
      then private.is_org_manager(current_setting('serviceflow.org_id', true)::uuid)
    else exists (select 1 from private.my_managed_org_ids())
  end
$function$;

CREATE OR REPLACE FUNCTION private.is_org_manager(requested_org_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(private.org_role(requested_org_id) in ('owner', 'admin', 'manager'), false)
$function$;

CREATE OR REPLACE FUNCTION private.is_org_member(requested_org_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select private.org_role(requested_org_id) is not null
$function$;

CREATE OR REPLACE FUNCTION private.is_platform_admin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (select 1 from public.platform_admins where user_id = auth.uid())
$function$;

CREATE OR REPLACE FUNCTION private.job_budget_used_minutes(requested_job_id uuid, budget_hourly_rate_cents integer)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(sum(
      greatest(0::numeric, extract(epoch from coalesce(entry.ended_at, now()) - entry.started_at) / 60::numeric)
      * coalesce(coalesce(pay.hourly_rate_cents, 3000)::numeric / budget_hourly_rate_cents, 1::numeric)), 0::numeric)::integer
  from public.time_entries entry
  left join lateral (
    select pay_rate.hourly_rate_cents
    from public.employee_pay_rates pay_rate
    where pay_rate.employee_id = entry.employee_id
      and pay_rate.effective_from <= (entry.started_at at time zone 'UTC')::date
    order by pay_rate.effective_from desc
    limit 1
  ) pay on true
  where entry.job_id = requested_job_id and entry.status <> 'deleted'::text
$function$;

CREATE OR REPLACE FUNCTION private.labour_budget_settings(requested_org_id uuid)
 RETURNS TABLE(allocation_percent numeric, planning_hourly_rate_cents integer, cost_target_percent numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select
    coalesce(nullif(o.settings #>> '{labour_budget,allocation_percent}', '')::numeric, 37),
    coalesce(nullif(o.settings #>> '{labour_budget,planning_hourly_rate_cents}', '')::integer, 3000),
    coalesce(nullif(o.settings #>> '{labour_budget,cost_target_percent}', '')::numeric, 40)
  from (select 1) anchor
  left join public.organizations o on o.id = requested_org_id
$function$;

CREATE OR REPLACE FUNCTION private.latest_record_for_contact(requested_contact uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select d.id from public.project_directory d
  where d.contact_id = requested_contact and d.trashed_at is null
  order by (d.archived_at is null) desc, d.created_at desc
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.line_item_totals(items jsonb, tax_rate numeric, discount_percent numeric, discount_amount bigint, OUT subtotal_cents bigint, OUT discount_cents bigint, OUT tax_cents bigint, OUT total_cents bigint)
 RETURNS record
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  with lines as (
    select i, round((i ->> 'quantity')::numeric * (i ->> 'unitPriceCents')::numeric) as amount,
      not coalesce((i ->> 'optional')::boolean, false) or coalesce((i ->> 'selected')::boolean, false) as included
    from jsonb_array_elements(coalesce(items, '[]'::jsonb)) i
  ), sums as (
    select coalesce(sum(amount) filter (where included), 0) as subtotal,
      coalesce(bool_or(i ? 'taxRatePercent'), false) as line_tax from lines
  ), discounted as (
    select subtotal, line_tax, greatest(0, least(subtotal,
      coalesce(discount_amount::numeric, round(subtotal * coalesce(discount_percent, 0) / 100)))) as discount from sums
  ), calculated as (
    select subtotal, discount, case when line_tax then
      (select coalesce(sum(round(l.amount * case when d.subtotal > 0 then (d.subtotal - d.discount) / d.subtotal else 1 end
        * coalesce((l.i ->> 'taxRatePercent')::numeric, tax_rate, 0) / 100)), 0) from lines l where l.included)
      else round((subtotal - discount) * coalesce(tax_rate, 0) / 100) end as tax
    from discounted d
  )
  select subtotal::bigint, discount::bigint, tax::bigint, (subtotal - discount + tax)::bigint from calculated
$function$;

CREATE OR REPLACE FUNCTION private.line_item_totals(items jsonb, tax_rate numeric, OUT subtotal_cents bigint, OUT tax_cents bigint, OUT total_cents bigint)
 RETURNS record
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select t.subtotal_cents, t.tax_cents, t.total_cents
  from private.line_item_totals(items, tax_rate, null::numeric, null::bigint) t
$function$;

CREATE OR REPLACE FUNCTION private.manage_team_account__unscoped(requested_actor uuid, requested_user uuid, requested_role text DEFAULT NULL::text, requested_active boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.acting_org_id();
  actor public.org_members%rowtype;
  target public.org_members%rowtype;
  profile public.employees%rowtype;
  next_role text;
  next_active boolean;
begin
  if requested_role is null and requested_active is null then
    raise exception 'Choose an account change.' using errcode='22023';
  end if;
  if requested_role is not null and requested_role not in ('admin','manager','painter') then
    raise exception 'Invalid role.' using errcode='22023';
  end if;
  -- All account updates share the lock so actor/target privileges cannot race.
  perform pg_catalog.pg_advisory_xact_lock(917263541);
  select * into actor from public.org_members
  where org_id = company and user_id = requested_actor for update;
  if not found or not actor.is_active or actor.role not in ('owner','admin','manager') then
    raise exception 'Manager access required.' using errcode='42501';
  end if;
  select * into target from public.org_members
  where org_id = company and user_id = requested_user for update;
  if not found then raise exception 'Employee not found.' using errcode='P0002'; end if;

  next_role := case
    when requested_role is null then target.role
    when requested_role = 'painter' then 'crew'
    when requested_role = 'admin' and target.role = 'owner' then 'owner'
    else requested_role
  end;
  next_active := coalesce(requested_active, target.is_active);

  if actor.role not in ('owner','admin') and (target.role in ('owner','admin') or next_role = 'admin') then
    raise exception 'Only admins can manage admin accounts.' using errcode='42501';
  end if;
  if target.role = 'owner' and (next_role <> 'owner' or not next_active) then
    raise exception 'The company owner''s account can''t be changed here.' using errcode='42501';
  end if;
  if actor.user_id = target.user_id and (next_role <> target.role or not next_active) then
    raise exception 'Another admin must change your role or deactivate your account.' using errcode='42501';
  end if;
  if target.role in ('owner','admin') and target.is_active
    and (next_role not in ('owner','admin') or not next_active)
    and not exists (
      select 1 from public.org_members
      where org_id = company and role in ('owner','admin') and is_active and user_id <> target.user_id
    ) then
    raise exception 'Keep at least one active admin.' using errcode='22023';
  end if;

  update public.org_members
  set role = next_role, is_active = next_active, updated_at = now()
  where org_id = company and user_id = target.user_id
  returning * into target;


  select * into profile from public.employees where id = target.user_id;
  return jsonb_build_object('id', target.user_id, 'full_name', profile.full_name, 'email', profile.email,
    'role', case target.role when 'crew' then 'painter' when 'owner' then 'admin' else target.role end,
    'is_active', target.is_active);
end
$function$;

CREATE OR REPLACE FUNCTION private.match_contact(company uuid, requested_channel text, address text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.id from public.contacts c
  where c.org_id = company and nullif(btrim(address), '') is not null
    and case when requested_channel = 'email'
      then lower(btrim(c.email)) = lower(btrim(address)) or c.normalized_email = lower(btrim(address))
      else private.phone_key(c.phone) = private.phone_key(address)
        or right(c.normalized_phone, 10) = private.phone_key(address) end
  order by (c.kind = 'customer') desc, c.updated_at desc
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.message_kind(m outbound_messages)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when m.drip_step_id is not null or m.enrollment_id is not null then 'drip'
    when m.reminder_rule_id is not null or m.appointment_id is not null then 'reminder'
    when m.document_kind is not null then 'document'
    else 'manual' end
$function$;

CREATE OR REPLACE FUNCTION private.message_preview(requested_body text, requested_subject text, has_attachments boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(
    nullif(left(btrim(regexp_replace(coalesce(requested_body, ''), '\s+', ' ', 'g')), 160), ''),
    nullif(btrim(requested_subject), ''),
    case when has_attachments then 'Attachment' end,
    '')
$function$;

CREATE OR REPLACE FUNCTION private.move_project_media(requested_media uuid, requested_source uuid, requested_destination uuid, expected_revision text, requested_revision uuid, commit_move boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  media_org uuid := (select org_id from public.job_media where id = requested_media);
  destination_org uuid := private.org_of_project(requested_destination);
begin
  if media_org is not null and destination_org is not null and media_org <> destination_org then
    raise exception 'Photos can only move within one company.' using errcode = '42501';
  end if;
  perform private.set_acting_org(coalesce(media_org, destination_org));
  return private.move_project_media__unscoped(
    requested_media, requested_source, requested_destination,
    expected_revision, requested_revision, commit_move);
end
$function$;

CREATE OR REPLACE FUNCTION private.move_project_media__unscoped(requested_media uuid, requested_source uuid, requested_destination uuid, expected_revision text, requested_revision uuid, commit_move boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
 media public.job_media%rowtype;
 destination public.project_workspace%rowtype;
 target_key text;
 extension text;
 plan jsonb;
begin
 if auth.uid() is null or not private.is_manager() then
  raise exception 'Only active managers can move media.' using errcode='42501';
 end if;
 if requested_revision is null or requested_source is null or requested_destination is null or requested_source=requested_destination then
  raise exception 'Choose a different destination project.' using errcode='22023';
 end if;
 insert into public.project_workspace(project_id,job_id,lead_id)
 select id,case when kind='job' then id end,case when kind='lead' then id end
 from public.project_directory where id in (requested_source,requested_destination)
 order by id on conflict(project_id) do nothing;
 perform 1 from public.project_workspace where project_id in (requested_source,requested_destination) order by project_id for update;
 select * into media from public.job_media where id=requested_media for update;
 if not found then raise exception 'Media not found.' using errcode='P0002'; end if;
 if media.source_metadata->>'photo_move_revision'=requested_revision::text then
  if coalesce(media.job_id,media.lead_id)=requested_destination and media.source_metadata->>'photo_move_source'=requested_source::text then
   return jsonb_build_object('already_moved',true,'target_key',media.object_key);
  end if;
  raise exception 'Move request was already used.' using errcode='PT409';
 end if;
 if coalesce(media.job_id,media.lead_id) is distinct from requested_source
    or (media.source_metadata->>'photo_move_revision') is distinct from expected_revision then
  raise exception 'This media was moved elsewhere. Refresh and try again.' using errcode='PT409';
 end if;
 if media.source_metadata->>'photo_trashed_at' is not null
    or exists(select 1 from public.project_workspace where project_id=requested_source and trashed_at is not null) then
  raise exception 'Restore media and its project before moving it.' using errcode='22023';
 end if;
 select * into destination from public.project_workspace where project_id=requested_destination and archived_at is null and trashed_at is null;
 if not found then raise exception 'Choose an active destination project.' using errcode='22023'; end if;
 extension := case media.mime_type when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp' when 'image/heic' then 'heic' when 'image/heif' then 'heif' when 'video/mp4' then 'mp4' when 'video/quicktime' then 'mov' end;
 if extension is null then raise exception 'Unsupported media type.' using errcode='22023'; end if;
 target_key := case when destination.job_id is not null then 'jobs/' else 'leads/' end || requested_destination::text || '/' || media.id::text || '~' || requested_revision::text || '.' || extension;
 plan := jsonb_build_object('already_moved',false,'source_key',media.object_key,'target_key',target_key,'byte_size',media.byte_size,'mime_type',media.mime_type,'media_type',media.media_type);
 if commit_move then
  update public.job_media set job_id=destination.job_id, lead_id=destination.lead_id, object_key=target_key,
   source_metadata=source_metadata || jsonb_build_object('photo_move_revision',requested_revision,'photo_move_source',requested_source,'photo_moved_by',auth.uid(),'photo_moved_at',clock_timestamp()),
   updated_at=clock_timestamp()
  where id=media.id;
 end if;
 return plan;
end $function$;

CREATE OR REPLACE FUNCTION private.my_managed_org_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.org_id
  from public.org_members m
  join public.organizations o on o.id = m.org_id
  where m.user_id = auth.uid()
    and m.is_active
    and m.role in ('owner', 'admin', 'manager')
    and o.status = 'active'
$function$;

CREATE OR REPLACE FUNCTION private.my_org_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.org_id
  from public.org_members m
  join public.organizations o on o.id = m.org_id
  where m.user_id = auth.uid() and m.is_active and o.status = 'active'
$function$;

CREATE OR REPLACE FUNCTION private.new_lead_intake_token()
 RETURNS text
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select encode(extensions.gen_random_bytes(24), 'hex')
$function$;

CREATE OR REPLACE FUNCTION private.new_public_token()
 RETURNS text
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select string_agg(
    substr('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789', get_byte(r.bytes, i) % 62 + 1, 1), '')
  from (select extensions.gen_random_bytes(12) as bytes) r, generate_series(0, 11) i
$function$;

CREATE OR REPLACE FUNCTION private.next_invoice_number(company uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform 1 from public.organizations where id = company for update;
  return coalesce((select max(number) from public.invoices where org_id = company), 1000) + 1;
end
$function$;

CREATE OR REPLACE FUNCTION private.normalize_lead_channel(raw_source text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when lower(btrim(coalesce(raw_source, ''))) = 'meta ads'
      or lower(btrim(coalesce(raw_source, ''))) like 'meta ads -%'
      then 'paid_social'
    when lower(btrim(coalesce(raw_source, ''))) in ('facebook', 'instagram')
      then 'organic_social'
    when lower(btrim(coalesce(raw_source, ''))) = 'website'
      or lower(btrim(coalesce(raw_source, ''))) = '/'
      or lower(btrim(coalesce(raw_source, ''))) like '/%'
      then 'website'
    when lower(btrim(coalesce(raw_source, ''))) = 'phone call'
      then 'phone'
    when lower(btrim(coalesce(raw_source, ''))) = 'mail'
      then 'mail'
    when lower(btrim(coalesce(raw_source, ''))) = 'word of mouth'
      then 'referral'
    when lower(btrim(coalesce(raw_source, ''))) = 'google'
      then 'organic_search'
    when lower(btrim(coalesce(raw_source, ''))) = 'other'
      then 'other'
    else 'unknown'
  end
$function$;

CREATE OR REPLACE FUNCTION private.normalize_invite_code(code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select upper(regexp_replace(coalesce(code, ''), '[^A-Za-z0-9]', '', 'g'))
$function$;

CREATE OR REPLACE FUNCTION private.notification_money(cents bigint)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when cents < 0 then '-' else '' end
    || to_char(abs(coalesce(cents, 0)) / 100.0, 'FM$999,999,990.00')
$function$;

CREATE OR REPLACE FUNCTION private.notify_change_order_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  customer text;
  link text := format('/jobs/%s/change-orders/%s', new.job_id, new.id);
begin
  begin
    select nullif(btrim(c.name), '') into customer
    from public.jobs j join public.contacts c on c.id = j.contact_id
    where j.id = new.job_id;
    customer := coalesce(customer, 'The customer');
    if new.status = 'accepted' then
      perform private.notify_record(new.org_id, new.job_id, 'change_order_accepted',
        format('%s accepted change order #%s', customer, new.number),
        concat_ws(' · ', new.name, private.notification_money(new.amount_cents),
          'signed by ' || nullif(btrim(new.signed_name), '')),
        link);
    else
      perform private.notify_record(new.org_id, new.job_id, 'change_order_declined',
        format('%s declined change order #%s', customer, new.number),
        concat_ws(' · ', new.name,
          coalesce('Reason: ' || nullif(btrim(new.decline_reason), ''), 'No reason given')),
        link);
    end if;
  exception when others then
    raise warning 'Change order notification failed for %: %', new.id, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.notify_invoice_payment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  invoice public.invoices%rowtype;
  customer text;
  paid bigint;
begin
  if to_jsonb(new) ->> 'source' = 'stripe' then
    return null;
  end if;
  begin
    select * into invoice from public.invoices where id = new.invoice_id;
    select nullif(btrim(c.name), '') into customer
    from public.jobs j join public.contacts c on c.id = j.contact_id
    where j.id = invoice.job_id;
    paid := (select coalesce(sum(amount_cents), 0) from public.invoice_payments where invoice_id = invoice.id);
    perform private.notify_record(invoice.org_id, invoice.job_id, 'invoice_paid',
      format('%s paid invoice #%s', coalesce(customer, 'The customer'), invoice.number),
      concat_ws(' · ',
        private.notification_money(new.amount_cents)
          || case when new.method = 'other' then '' else ' by ' || new.method end,
        case when paid >= invoice.amount_cents then 'Paid in full'
          else private.notification_money(invoice.amount_cents - paid) || ' still owing' end),
      format('/jobs/%s/invoices/%s', invoice.job_id, invoice.id));
  exception when others then
    raise warning 'Payment notification failed for %: %', new.id, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.notify_invoice_viewed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  customer text;
begin
  if auth.uid() is not null then
    return null;
  end if;
  begin
    select nullif(btrim(c.name), '') into customer
    from public.jobs j join public.contacts c on c.id = j.contact_id
    where j.id = new.job_id;
    perform private.notify_record(new.org_id, new.job_id, 'invoice_viewed',
      format('%s viewed invoice #%s', coalesce(customer, 'The customer'), new.number),
      concat_ws(' · ', new.name, private.notification_money(new.amount_cents)),
      format('/jobs/%s/invoices/%s', new.job_id, new.id));
  exception when others then
    raise warning 'Invoice notification failed for %: %', new.id, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.notify_new_lead()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  lead public.leads%rowtype;
  customer text;
begin
  begin
    select * into lead from public.leads where id = new.id;
    -- Staff-added leads, imports by staff and old records arriving late tell nobody.
    if not found or auth.uid() is not null
        or coalesce(lead.metadata ->> 'created_by', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-'
        or coalesce(lead.created_at, lead.captured_at, now()) < now() - interval '2 days' then
      return null;
    end if;
    select nullif(btrim(c.name), '') into customer from public.contacts c where c.id = lead.contact_id;
    perform private.notify_record(lead.org_id, lead.id, 'new_lead',
      'New lead' || coalesce(': ' || customer, ''),
      nullif(concat_ws(' · ', nullif(btrim(lead.source), ''), nullif(btrim(lead.address), '')), ''),
      '/deals/' || lead.id);
  exception when others then
    raise warning 'Lead notification failed for %: %', new.id, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.notify_proposal_activity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  customer text;
  link text := '/deals/' || new.lead_id || '?tab=proposals';
begin
  begin
    select nullif(btrim(c.name), '') into customer
    from public.leads l join public.contacts c on c.id = l.contact_id
    where l.id = new.lead_id;
    customer := coalesce(customer, 'The customer');
    if old.status = 'sent' and new.status = 'accepted' then
      perform private.notify_record(new.org_id, new.lead_id, 'proposal_accepted',
        format('%s accepted %s', customer, new.name),
        concat_ws(' · ', 'Signed by ' || nullif(btrim(new.signed_name), ''),
          private.notification_money(new.amount_cents)),
        link);
    elsif old.status = 'sent' and new.status = 'declined' then
      perform private.notify_record(new.org_id, new.lead_id, 'proposal_declined',
        format('%s declined %s', customer, new.name),
        coalesce('Reason: ' || nullif(btrim(new.decline_reason), ''), 'No reason given'),
        link);
    -- A signed-in user opening the customer link is staff previewing it.
    elsif old.viewed_at is null and new.viewed_at is not null and auth.uid() is null then
      perform private.notify_record(new.org_id, new.lead_id, 'proposal_viewed',
        format('%s viewed %s', customer, new.name),
        'Proposal · ' || private.notification_money(new.amount_cents),
        link);
    end if;
  exception when others then
    raise warning 'Proposal notification failed for %: %', new.id, sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.notify_record(company uuid, requested_record uuid, requested_kind text, requested_title text, requested_body text DEFAULT NULL::text, requested_link text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  owners uuid[];
begin
  select array_remove(array[d.salesperson_id, d.project_manager_id], null) into owners
  from public.deal_settings d
  where d.record_id in (requested_record, (select lead_id from public.jobs where id = requested_record))
    and d.org_id = company
    and (d.salesperson_id is not null or d.project_manager_id is not null)
  order by (d.record_id = requested_record) desc
  limit 1;
  if coalesce(cardinality(owners), 0) = 0 then
    select array_agg(m.user_id) into owners
    from public.org_members m
    where m.org_id = company and m.is_active and m.role in ('owner', 'admin', 'manager');
  end if;
  insert into public.notifications (org_id, user_id, kind, title, body, link, record_id)
  select distinct company, person, requested_kind, left(requested_title, 200), left(requested_body, 1000),
    requested_link, requested_record
  from unnest(coalesce(owners, '{}')) person
  where person is distinct from auth.uid();
end
$function$;

CREATE OR REPLACE FUNCTION private.open_staff_added_leads()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  begin
    insert into public.lead_openings (lead_id, org_id, opened_by)
    select n.id, n.org_id, auth.uid()
    from new_rows n
    where auth.uid() is not null
       or coalesce(n.metadata ->> 'created_by', '') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-'
       or coalesce(n.created_at, n.captured_at, now()) < now() - interval '2 days'
    on conflict (lead_id) do nothing;
  exception when others then
    raise warning 'Could not mark staff-added leads as opened: %', sqlerrm;
  end;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.opt_out_reason(m outbound_messages)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select 'Customer opted out of '
    || case o.category when 'drips' then 'follow-up ' when 'reminders' then 'reminder ' else '' end
    || case m.channel when 'email' then 'emails.' else 'texts.' end
  from public.message_opt_outs o
  where m.to_override is null and o.contact_id = m.contact_id and o.channel = m.channel
    and (o.category = 'all'
      or o.category = case private.message_kind(m) when 'drip' then 'drips' when 'reminder' then 'reminders' end)
  order by o.category = 'all' desc
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.org_of_project(project_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(
    (select org_id from public.jobs where id = project_id),
    (select org_id from public.leads where id = project_id)
  )
$function$;

CREATE OR REPLACE FUNCTION private.org_role(requested_org_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select m.role
  from public.org_members m
  join public.organizations o on o.id = m.org_id
  where m.org_id = requested_org_id
    and m.user_id = auth.uid()
    and m.is_active
    and o.status = 'active'
$function$;

CREATE OR REPLACE FUNCTION private.payable_invoice(requested_token text)
 RETURNS invoices
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select i.* from public.invoices i
  where char_length(requested_token) >= 12
    and ((i.public_token = requested_token and i.status <> 'draft')
      or i.id = (
        select d.id from public.quotes q
        join public.invoices d on d.source_quote_id = q.id and d.kind = 'deposit'
        where q.public_token = requested_token and q.status = 'accepted'
        order by d.created_at limit 1))
  limit 1
$function$;

CREATE OR REPLACE FUNCTION private.payment_offer(target invoices, fee_percent numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  paid bigint := (select coalesce(sum(amount_cents), 0) from public.invoice_payments where invoice_id = target.id);
  balance bigint := greatest(target.amount_cents - paid, 0);
  fee bigint := round(balance * coalesce(fee_percent, 0) / 100)::bigint;
  reason text := case
    when target.status = 'void' then 'void'
    when balance = 0 then 'paid'
    when public.is_historical_job_accounting_locked(target.job_id) then 'locked'
  end;
begin
  return jsonb_build_object(
    'payable', reason is null, 'reason', reason,
    'invoiceNumber', target.number, 'invoiceName', target.name, 'invoiceKind', target.kind,
    'balanceCents', balance, 'paidCents', paid,
    'feePercent', coalesce(fee_percent, 0),
    'feeCents', case when reason is null then fee else 0 end,
    'chargeCents', case when reason is null then balance + fee else 0 end);
end
$function$;

CREATE OR REPLACE FUNCTION private.phone_key(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when length(d) >= 7 then right(d, 10) end
  from (select regexp_replace(coalesce(value, ''), '\D', '', 'g') as d) x
$function$;

CREATE OR REPLACE FUNCTION private.phone_match_key(value text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when length(d) >= 7 then right(d, 10) end
  from (select regexp_replace(coalesce(value, ''), '[^0-9]', '', 'g') as d) x
$function$;

CREATE OR REPLACE FUNCTION private.pipeline_placement_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage public.pipeline_stages%rowtype;
  record_org uuid;
begin
  select * into stage from public.pipeline_stages where id = new.stage_id;
  if stage.pipeline = 'sales' then
    select org_id into record_org from public.leads where id = new.record_id;
  else
    select org_id into record_org from public.jobs where id = new.record_id;
  end if;
  if record_org is null or record_org <> stage.org_id then
    raise exception 'That card does not belong in this pipeline.' using errcode = '42501';
  end if;
  new.org_id := stage.org_id;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.placeholder_values(target_record uuid, company uuid, customer_id uuid, base_url text, make_portal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  org public.organizations%rowtype;
  job_row public.jobs%rowtype;
  lead_row public.leads%rowtype;
  customer public.contacts%rowtype;
  seller public.employees%rowtype;
  next_visit timestamptz;
  site text := coalesce(nullif(rtrim(btrim(base_url), '/'), ''), nullif(current_setting('app.settings.site_url', true), ''));
  full_name text;
  portal text;
  proposal text;
  result jsonb;
begin
  select * into org from public.organizations where id = company;
  if target_record is not null then
    select * into job_row from public.jobs where id = target_record and org_id = company;
    select * into lead_row from public.leads where id = coalesce(job_row.lead_id, target_record) and org_id = company;
  end if;
  select * into customer from public.contacts
  where id = coalesce(customer_id, job_row.contact_id, lead_row.contact_id) and org_id = company;
  -- A job without its own salesperson uses its deal's.
  select e.* into seller
  from public.deal_settings d
  join public.employees e on e.id = d.salesperson_id
  where d.org_id = company and d.record_id in (target_record, lead_row.id)
  order by d.record_id = target_record desc
  limit 1;
  select min(a.starts_at) into next_visit
  from public.appointments a
  where a.org_id = company and a.project_id in (target_record, lead_row.id)
    and a.status = 'scheduled' and a.starts_at > now();
  if customer.id is not null and customer.kind = 'customer' then
    if make_portal then
      insert into public.customer_portals (contact_id, org_id, token)
      values (customer.id, company, private.new_public_token())
      on conflict (contact_id) do nothing;
    end if;
    select site || '/portal/' || p.token into portal
    from public.customer_portals p where p.contact_id = customer.id and p.org_id = company;
  end if;

  full_name := btrim(coalesce(customer.name, ''));
  result := jsonb_build_object(
    'first_name', coalesce(nullif(split_part(full_name, ' ', 1), ''), 'there'),
    'last_name', btrim(regexp_replace(full_name, '^\S+\s*', '')),
    'full_name', full_name,
    'name', full_name,
    'company', coalesce(org.name, ''),
    'company_phone', coalesce(org.phone, ''),
    'salesperson_name', coalesce(btrim(seller.full_name), ''),
    'salesperson_phone', coalesce(btrim(seller.phone), ''),
    'project_address', coalesce(nullif(btrim(job_row.formatted_address), ''), nullif(btrim(job_row.address_line_1), ''),
      nullif(btrim(lead_row.address), ''), ''),
    'appointment_date', coalesce(to_char(next_visit at time zone org.timezone, 'FMDay, FMMonth FMDD'), ''),
    'appointment_time', coalesce(to_char(next_visit at time zone org.timezone, 'FMHH12:MI AM'), ''),
    'review_link', coalesce(org.settings #>> '{reviews,link}', ''),
    'portal_link', coalesce(portal, ''));
  if base_url is not null then
    select site || '/p/' || q.public_token into proposal
    from public.quotes q
    where q.lead_id = lead_row.id and q.status in ('sent', 'accepted') and q.public_token is not null
    order by q.sent_at desc nulls last
    limit 1;
    result := result || jsonb_build_object('proposal_link', coalesce(proposal, ''), 'document_link', coalesce(proposal, ''));
  end if;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.portal_channel_mode(requested_contact uuid, requested_channel text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case
    when bool_or(category = 'all') then 'none'
    when bool_or(category = 'drips') then 'no_drips'
    when bool_or(category = 'reminders') then 'no_reminders'
    else 'all' end
  from public.message_opt_outs
  where contact_id = requested_contact and channel = requested_channel
$function$;

CREATE OR REPLACE FUNCTION private.portal_contact(requested_token text)
 RETURNS contacts
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.* from public.customer_portals p
  join public.contacts c on c.id = p.contact_id and c.org_id = p.org_id
  where requested_token is not null and char_length(requested_token) >= 12 and p.token = requested_token
$function$;

CREATE OR REPLACE FUNCTION private.preference_choice(requested_contact uuid, requested_channel text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((
    select category from public.message_opt_outs
    where contact_id = requested_contact and channel = requested_channel
    order by category = 'all' desc, category
    limit 1), 'none')
$function$;

CREATE OR REPLACE FUNCTION private.project_document_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' then
    new.org_id := private.org_of_project(new.project_id);
    if new.org_id is null then
      raise exception 'Project not found.' using errcode = 'P0002';
    end if;
  else
    if new.project_id <> old.project_id or new.org_id <> old.org_id then
      raise exception 'Documents stay with their project.' using errcode = '42501';
    end if;
    new.updated_at := now();
    new.updated_by := coalesce(auth.uid(), new.updated_by);
  end if;

  if tg_table_name = 'project_documents' then
    if tg_op = 'INSERT' and new.storage_path is not null
      and split_part(new.storage_path, '/', 1) <> new.project_id::text then
      raise exception 'File is stored under another project.' using errcode = '42501';
    end if;
    if tg_op = 'UPDATE' and (
      new.storage_path is distinct from old.storage_path or new.kind <> old.kind
    ) then
      raise exception 'A document keeps its file.' using errcode = '42501';
    end if;
    if new.folder_id is not null and not exists (
      select 1 from public.project_document_folders f
      where f.id = new.folder_id and f.project_id = new.project_id
    ) then
      raise exception 'Folder belongs to another project.' using errcode = '42501';
    end if;
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.project_document_template_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' then
    new.org_id := coalesce(new.org_id, private.web_org_id());
  else
    if new.org_id <> old.org_id then
      raise exception 'Templates stay with their company.' using errcode = '42501';
    end if;
    new.updated_at := now();
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.proposal_document(found_quote quotes, create_portal boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  sums record;
  deposit bigint;
begin
  select * into sums from private.line_item_totals(found_quote.line_items, found_quote.tax_rate_percent,
    found_quote.discount_percent, found_quote.discount_cents);
  deposit := coalesce(found_quote.deposit_cents,
    round(sums.total_cents * coalesce(found_quote.deposit_percent, 0) / 100)::bigint);
  return (
    select jsonb_build_object(
      'kind', 'proposal',
      'name', found_quote.name, 'status', found_quote.status,
      'items', found_quote.line_items, 'taxRatePercent', found_quote.tax_rate_percent,
      'subtotalCents', sums.subtotal_cents, 'discountCents', sums.discount_cents,
      'taxCents', sums.tax_cents, 'totalCents', sums.total_cents,
      'discount', jsonb_build_object('percent', found_quote.discount_percent, 'cents', found_quote.discount_cents),
      'packages', found_quote.packages, 'selectedPackageId', found_quote.selected_package_id,
      'validUntil', found_quote.valid_until,
      'expired', found_quote.status = 'sent' and private.proposal_expired(found_quote.org_id, found_quote.valid_until),
      'depositPercent', found_quote.deposit_percent, 'depositCents', deposit,
      'intro', found_quote.intro, 'terms', found_quote.terms,
      'sentAt', found_quote.sent_at, 'signedName', found_quote.signed_name,
      'signedAt', found_quote.signed_at, 'signatureImage', found_quote.signature_image, 'declinedAt', found_quote.declined_at,
      'customer', jsonb_build_object('name', c.name, 'email', c.email, 'phone', c.phone,
        'address', l.address),
      'company', private.public_company(found_quote.org_id),
      'assets', private.public_assets(found_quote.id),
      'portalToken', case when create_portal then private.document_portal_token(c.id)
        else (select p.token from public.customer_portals p where p.contact_id = c.id) end,
      'depositPaid', coalesce((
        select bool_and(coalesce((select sum(p.amount_cents) from public.invoice_payments p where p.invoice_id = d.id), 0) >= d.amount_cents)
        from public.invoices d
        where d.source_quote_id = found_quote.id and d.kind = 'deposit' and d.status <> 'void'), false),
      'companyDocuments', case when found_quote.include_company_documents then coalesce((
        select jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'path', d.storage_path,
          'mimeType', d.mime_type, 'byteSize', d.byte_size) order by d.name)
        from public.company_documents d where d.org_id = found_quote.org_id), '[]'::jsonb)
        else '[]'::jsonb end)
    from public.leads l
    join public.contacts c on c.id = l.contact_id
    where l.id = found_quote.lead_id);
end
$function$;

CREATE OR REPLACE FUNCTION private.proposal_expired(company uuid, valid_until date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(valid_until < (now() at time zone coalesce(
    (select nullif(o.timezone, '') from public.organizations o where o.id = company), 'America/Toronto'))::date, false)
$function$;

CREATE OR REPLACE FUNCTION private.public_assets(requested_document uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'kind', a.kind, 'name', a.name,
      'path', a.storage_path, 'mimeType', a.mime_type, 'byteSize', a.byte_size) order by a.position, a.created_at), '[]'::jsonb)
  from public.document_assets a where a.document_id = requested_document
$function$;

CREATE OR REPLACE FUNCTION private.public_company(company uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('name', o.name, 'phone', o.phone, 'address', o.address,
    'logoPath', o.settings ->> 'logo_path', 'brandColor', o.settings ->> 'brand_color',
    'page', coalesce(o.settings -> 'proposal_page', '{}'::jsonb),
    'reviewLink', nullif(o.settings #>> '{reviews,link}', ''),
    'timezone', o.timezone)
  from public.organizations o where o.id = company
$function$;

CREATE OR REPLACE FUNCTION private.publish_quote__unscoped(requested_lead_id uuid, requested_quote_id uuid, requested_name text, requested_amount_cents bigint, requested_calculator_doc jsonb, requested_status text DEFAULT 'draft'::text)
 RETURNS quotes
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result public.quotes%rowtype;
begin
  if not private.is_manager() then raise exception 'Manager access required'; end if;
  if requested_status not in ('draft', 'sent', 'accepted', 'declined', 'expired', 'superseded') then
    raise exception 'Invalid quote status';
  end if;
  insert into public.quotes (
    id, lead_id, name, status, amount_cents, calculator_doc,
    accepted_at, source, metadata, created_at, updated_at
  ) values (
    coalesce(requested_quote_id, extensions.gen_random_uuid()),
    requested_lead_id,
    coalesce(nullif(btrim(requested_name), ''), 'Quote'),
    requested_status,
    greatest(coalesce(requested_amount_cents, 0), 0),
    requested_calculator_doc,
    case when requested_status = 'accepted' then now() else null end,
    'app',
    jsonb_build_object('published_by', auth.uid()),
    now(),
    now()
  )
  on conflict (id) do update set
    name = excluded.name,
    amount_cents = excluded.amount_cents,
    calculator_doc = excluded.calculator_doc,
    status = excluded.status,
    accepted_at = case
      when excluded.status = 'accepted' then coalesce(public.quotes.accepted_at, now())
      else public.quotes.accepted_at
    end,
    metadata = public.quotes.metadata || jsonb_build_object('published_by', auth.uid()),
    updated_at = now()
  returning * into result;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.queue_calendar_sync(target_user uuid, requested_kind text, requested_source uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into private.calendar_sync_queue (user_id, source_kind, source_id)
  values (target_user, requested_kind, requested_source)
  on conflict (user_id, source_kind, source_id) do update
    set queued_at = now(), lease_until = null, attempts = 0, last_error = null
$function$;

CREATE OR REPLACE FUNCTION private.queue_schedule_messages(requested_target text, requested_source uuid, send_confirmation boolean, was_rescheduled boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  appt public.appointments%rowtype;
  job_row public.jobs%rowtype;
  company uuid;
  project uuid;
  starts timestamptz;
  ends timestamptz;
  appt_kind text;
  zone text;
  customer uuid;
  rr public.reminder_rules%rowtype;
  send_at timestamptz;
begin
  if requested_target = 'appointment' then
    select * into appt from public.appointments where id = requested_source;
    if not found then
      return;
    end if;
    update public.outbound_messages set status = 'cancelled', error = 'Appointment changed.'
    where appointment_id = requested_source and status = 'queued';
    if appt.status <> 'scheduled' then
      return;
    end if;
    company := appt.org_id;
    project := appt.project_id;
    starts := appt.starts_at;
    ends := appt.ends_at;
    appt_kind := appt.kind;
  else
    select * into job_row from public.jobs where id = requested_source;
    if not found then
      return;
    end if;
    update public.outbound_messages set status = 'cancelled', error = 'Job dates changed.'
    where record_id = requested_source and appointment_id is null
      and reminder_rule_id is not null and status = 'queued';
    if job_row.scheduled_on is null or job_row.archived_at is not null
      or job_row.status not in ('scheduled', 'active') then
      return;
    end if;
    company := job_row.org_id;
    project := job_row.id;
  end if;

  select timezone into zone from public.organizations where id = company;
  if requested_target = 'job' then
    starts := (job_row.scheduled_on + coalesce(job_row.scheduled_start_time, time '08:00')) at time zone zone;
    ends := (coalesce(job_row.scheduled_end_on, job_row.scheduled_on)
      + coalesce(job_row.scheduled_end_time, time '17:00')) at time zone zone;
  end if;
  customer := coalesce(
    (select contact_id from public.leads where id = project),
    (select contact_id from public.jobs where id = project));

  for rr in
    select * from public.reminder_rules r
    where r.org_id = company and r.is_enabled and r.target = requested_target
      and (r.appointment_kind is null or r.appointment_kind = appt_kind)
      -- An appointment sends only the messages ticked when it was booked;
      -- one booked before there was a choice sends every one.
      and (requested_target <> 'appointment' or appt.message_rule_ids is null or r.id = any(appt.message_rule_ids))
  loop
    if rr.trigger = 'confirmation' then
      if not send_confirmation then
        continue;
      end if;
      send_at := now();
    else
      send_at := starts - make_interval(mins => rr.offset_minutes);
      if send_at <= now() then
        continue;
      end if;
    end if;
    insert into public.outbound_messages (
      org_id, record_id, contact_id, appointment_id, reminder_rule_id, channel, subject, body,
      scheduled_for, created_by)
    values (
      company, project, customer,
      case when requested_target = 'appointment' then requested_source end,
      rr.id, rr.channel,
      private.fill_schedule_placeholders(rr.subject, starts, ends, appt_kind, zone, was_rescheduled),
      private.fill_schedule_placeholders(rr.body, starts, ends, appt_kind, zone, was_rescheduled),
      send_at, auth.uid());
  end loop;
end
$function$;

CREATE OR REPLACE FUNCTION private.record_location_update__unscoped(point jsonb, tracking jsonb DEFAULT NULL::jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor_id uuid := auth.uid();
  requested_entry_id uuid := nullif(point ->> 'time_entry_id', '')::uuid;
  requested_job_id uuid := nullif(point ->> 'job_id', '')::uuid;
begin
  if actor_id is null or not private.acting_member() then
    raise exception 'Active employee profile required';
  end if;
  if requested_entry_id is not null and not exists (
    select 1 from public.time_entries entry
    where entry.id = requested_entry_id and entry.employee_id = actor_id
  ) then
    raise exception 'Time entry does not belong to the current employee';
  end if;

  insert into public.employee_location_points (
    id, client_event_id, employee_id, time_entry_id, client_entry_id,
    job_id, latitude, longitude, accuracy_meters, speed_mps,
    heading_degrees, is_mocked, tracking_mode, event_type,
    distance_from_job_meters, is_on_site, captured_at, received_at, created_at
  ) values (
    coalesce(nullif(point ->> 'id', '')::uuid, extensions.gen_random_uuid()),
    nullif(point ->> 'client_event_id', ''),
    actor_id,
    requested_entry_id,
    nullif(point ->> 'client_entry_id', ''),
    requested_job_id,
    (point ->> 'latitude')::double precision,
    (point ->> 'longitude')::double precision,
    nullif(point ->> 'accuracy_meters', '')::double precision,
    nullif(point ->> 'speed_mps', '')::double precision,
    nullif(point ->> 'heading_degrees', '')::double precision,
    nullif(point ->> 'is_mocked', '')::boolean,
    coalesce(nullif(point ->> 'tracking_mode', ''), 'unknown'),
    coalesce(nullif(point ->> 'event_type', ''), 'location'),
    nullif(point ->> 'distance_from_job_meters', '')::integer,
    nullif(point ->> 'is_on_site', '')::boolean,
    coalesce(nullif(point ->> 'captured_at', '')::timestamptz, now()),
    now(),
    now()
  )
  on conflict (client_event_id) do nothing;

  if tracking is not null then
    insert into public.employee_tracking_status (
      employee_id, employee_email, employee_name, time_entry_id,
      client_entry_id, job_id, job_name, job_address, latitude,
      longitude, accuracy_meters, last_location_at, last_sync_at,
      tracking_mode, task_status, permission_foreground,
      permission_background, platform, app_version, last_error_code,
      metadata, created_at, updated_at
    )
    select
      actor_id,
      employee.email,
      employee.full_name,
      requested_entry_id,
      nullif(point ->> 'client_entry_id', ''),
      requested_job_id,
      job.name,
      coalesce(job.formatted_address, job.address_line_1),
      nullif(point ->> 'latitude', '')::double precision,
      nullif(point ->> 'longitude', '')::double precision,
      nullif(point ->> 'accuracy_meters', '')::double precision,
      coalesce(nullif(point ->> 'captured_at', '')::timestamptz, now()),
      now(),
      coalesce(nullif(tracking ->> 'tracking_mode', ''), 'unknown'),
      coalesce(nullif(tracking ->> 'task_status', ''), 'unknown'),
      nullif(tracking ->> 'permission_foreground', '')::boolean,
      nullif(tracking ->> 'permission_background', '')::boolean,
      nullif(tracking ->> 'platform', ''),
      nullif(tracking ->> 'app_version', ''),
      nullif(tracking ->> 'last_error_code', ''),
      coalesce(tracking -> 'metadata', '{}'::jsonb),
      now(),
      now()
    from public.employees employee
    left join public.jobs job on job.id = requested_job_id
    where employee.id = actor_id
    on conflict (employee_id) do update set
      time_entry_id = excluded.time_entry_id,
      client_entry_id = excluded.client_entry_id,
      job_id = excluded.job_id,
      job_name = excluded.job_name,
      job_address = excluded.job_address,
      latitude = excluded.latitude,
      longitude = excluded.longitude,
      accuracy_meters = excluded.accuracy_meters,
      last_location_at = excluded.last_location_at,
      last_sync_at = excluded.last_sync_at,
      tracking_mode = excluded.tracking_mode,
      task_status = excluded.task_status,
      permission_foreground = excluded.permission_foreground,
      permission_background = excluded.permission_background,
      platform = excluded.platform,
      app_version = excluded.app_version,
      last_error_code = excluded.last_error_code,
      metadata = excluded.metadata,
      updated_at = now();
  end if;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION private.record_time_entry_command__unscoped(action text, command jsonb, next_command jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor_id uuid := auth.uid();
  actor public.employees%rowtype;
  target public.time_entries%rowtype;
  target_id uuid;
  requested_job_id uuid;
  requested_task_id uuid;
  requested_client_id text;
  event_name text;
  result jsonb;
begin
  if actor_id is null then
    raise exception 'Authentication required';
  end if;

  select * into actor
  from public.employees employee
  where employee.id = actor_id and private.acting_member();
  if not found then
    raise exception 'Active employee profile required';
  end if;

  if action in ('task_start', 'task_stop', 'task_adjust') then
    raise exception 'Task timers have been removed';

  elsif action in ('job_issue', 'task_issue') then
    requested_task_id := nullif(command ->> 'task_id', '')::uuid;
    requested_job_id := nullif(command ->> 'job_id', '')::uuid;
    if requested_job_id is null and requested_task_id is not null then
      select task.job_id into requested_job_id
      from public.job_tasks task where task.id = requested_task_id;
    end if;
    if requested_job_id is null or not exists (
      select 1 from public.jobs job where job.id = requested_job_id
    ) then
      raise exception 'A valid job_id is required';
    end if;
    insert into public.job_issues (
      id, client_id, job_id, task_id, employee_id, issue_type,
      reason, note, minutes_over, metadata, created_at
    ) values (
      extensions.gen_random_uuid(), nullif(command ->> 'client_id', ''),
      requested_job_id, requested_task_id, actor_id,
      case when action = 'task_issue' then 'task_over_budget' else 'job_over_budget' end,
      coalesce(nullif(command ->> 'reason', ''), 'other'),
      nullif(command ->> 'note', ''),
      greatest(0, coalesce(nullif(command ->> 'minutes_over', '')::integer, 0)),
      coalesce(command -> 'metadata', '{}'::jsonb), now()
    )
    on conflict (client_id) where client_id is not null do nothing
    returning id into target_id;
    return jsonb_build_object('id', target_id, 'duplicate', target_id is null);
  end if;

  if action = 'switch' then
    result := jsonb_build_object(
      'completed_entry',
      public.record_time_entry_command('clock_out', command, null),
      'active_entry',
      public.record_time_entry_command('clock_in', next_command, null)
    );
    return result;
  end if;

  requested_client_id := nullif(btrim(command ->> 'client_entry_id'), '');

  if action = 'clock_in' then
    if requested_client_id is null then
      raise exception 'client_entry_id is required';
    end if;

    select * into target
    from public.time_entries entry
    where entry.client_entry_id = requested_client_id
    for update;
    if found then
      if target.employee_id <> actor_id and not private.is_manager() then
        raise exception 'Time entry belongs to another employee';
      end if;
      return to_jsonb(target);
    end if;

    if exists (
      select 1
      from public.time_entries entry
      where entry.employee_id = actor_id
        and entry.status = 'active'
        and entry.ended_at is null
    ) then
      raise exception 'Employee already has an active time entry';
    end if;

    requested_job_id := nullif(command ->> 'job_id', '')::uuid;
    if requested_job_id is null or not exists (
      select 1 from public.jobs job where job.id = requested_job_id
    ) then
      raise exception 'A valid job_id is required';
    end if;

    target_id := coalesce(nullif(command ->> 'server_id', '')::uuid, extensions.gen_random_uuid());
    insert into public.time_entries (
      id, client_entry_id, employee_id, job_id, employee_email,
      employee_name, job_name, job_address, original_started_at,
      started_at, status, clock_in_latitude, clock_in_longitude,
      last_distance_meters, is_on_site, segments, notes, created_at, updated_at
    )
    select
      target_id,
      requested_client_id,
      actor_id,
      job.id,
      actor.email,
      coalesce(actor.full_name, actor.email, 'Painter'),
      job.name,
      coalesce(job.formatted_address, job.address_line_1),
      coalesce(
        nullif(command ->> 'original_started_at', '')::timestamptz,
        nullif(command ->> 'started_at', '')::timestamptz,
        now()
      ),
      coalesce(nullif(command ->> 'started_at', '')::timestamptz, now()),
      'active',
      nullif(command ->> 'clock_in_latitude', '')::double precision,
      nullif(command ->> 'clock_in_longitude', '')::double precision,
      nullif(command ->> 'last_distance_meters', '')::integer,
      nullif(command ->> 'is_on_site', '')::boolean,
      coalesce(command -> 'segments', '[]'::jsonb),
      nullif(command ->> 'reason', ''),
      now(),
      now()
    from public.jobs job
    where job.id = requested_job_id
    returning * into target;
    event_name := 'clock_in';

  elsif action in ('clock_out', 'adjust', 'delete', 'observation') then
    select * into target
    from public.time_entries entry
    where (
      nullif(command ->> 'server_id', '')::uuid is not null
      and entry.id = nullif(command ->> 'server_id', '')::uuid
    ) or (
      requested_client_id is not null
      and entry.client_entry_id = requested_client_id
    )
    order by entry.started_at desc
    limit 1
    for update;

    if not found then
      if action = 'delete' then return 'false'::jsonb; end if;
      raise exception 'Time entry not found';
    end if;
    if target.employee_id <> actor_id and not private.is_manager() then
      raise exception 'Time entry belongs to another employee';
    end if;

    if action = 'clock_out' then
      if target.status = 'active' then
        update public.time_entries entry
        set
          ended_at = coalesce(nullif(command ->> 'ended_at', '')::timestamptz, now()),
          status = 'completed',
          clock_in_latitude = coalesce(entry.clock_in_latitude, nullif(command ->> 'clock_in_latitude', '')::double precision),
          clock_in_longitude = coalesce(entry.clock_in_longitude, nullif(command ->> 'clock_in_longitude', '')::double precision),
          clock_out_latitude = coalesce(
            nullif(command ->> 'clock_out_latitude', '')::double precision,
            entry.clock_out_latitude
          ),
          clock_out_longitude = coalesce(
            nullif(command ->> 'clock_out_longitude', '')::double precision,
            entry.clock_out_longitude
          ),
          last_distance_meters = coalesce(
            nullif(command ->> 'last_distance_meters', '')::integer,
            entry.last_distance_meters
          ),
          is_on_site = coalesce(
            nullif(command ->> 'is_on_site', '')::boolean,
            entry.is_on_site
          ),
          segments = coalesce(command -> 'segments', entry.segments),
          notes = coalesce(nullif(command ->> 'reason', ''), entry.notes),
          updated_at = now()
        where entry.id = target.id
        returning * into target;
      end if;
      event_name := 'clock_out';

    elsif action = 'adjust' then
      if target.employee_id <> actor_id and not private.is_manager() then
        raise exception 'Only a manager can adjust another employee time entry';
      end if;
      update public.time_entries entry
      set
        original_started_at = coalesce(entry.original_started_at, entry.started_at),
        started_at = coalesce(nullif(command ->> 'started_at', '')::timestamptz, entry.started_at),
        start_edited_at = case
          when command ? 'started_at' then now()
          else entry.start_edited_at
        end,
        ended_at = case
          when command ? 'ended_at' then nullif(command ->> 'ended_at', '')::timestamptz
          else entry.ended_at
        end,
        status = case
          when command ? 'ended_at' and nullif(command ->> 'ended_at', '') is not null
            then 'completed'
          else entry.status
        end,
        adjustment_history = entry.adjustment_history || jsonb_build_array(
          jsonb_build_object(
            'adjusted_at', now(),
            'adjusted_by', actor_id,
            'source', coalesce(command ->> 'adjustment_source', 'app'),
            'previous_started_at', entry.started_at,
            'previous_ended_at', entry.ended_at
          )
        ),
        notes = coalesce(nullif(command ->> 'reason', ''), entry.notes),
        updated_at = now()
      where entry.id = target.id
      returning * into target;
      event_name := 'adjust';

    elsif action = 'delete' then
      update public.time_entries entry
      set status = 'deleted',
          ended_at = coalesce(entry.ended_at, now()),
          updated_at = now()
      where entry.id = target.id
      returning * into target;
      event_name := 'delete';

    else
      if target.status <> 'active' then
        return to_jsonb(target);
      end if;
      update public.time_entries entry
      set
        clock_in_latitude = coalesce(entry.clock_in_latitude, nullif(command ->> 'clock_in_latitude', '')::double precision),
        clock_in_longitude = coalesce(entry.clock_in_longitude, nullif(command ->> 'clock_in_longitude', '')::double precision),
        clock_out_latitude = coalesce(
          nullif(command ->> 'clock_out_latitude', '')::double precision,
          entry.clock_out_latitude
        ),
        clock_out_longitude = coalesce(
          nullif(command ->> 'clock_out_longitude', '')::double precision,
          entry.clock_out_longitude
        ),
        last_distance_meters = coalesce(
          nullif(command ->> 'last_distance_meters', '')::integer,
          entry.last_distance_meters
        ),
        is_on_site = coalesce(
          nullif(command ->> 'is_on_site', '')::boolean,
          entry.is_on_site
        ),
        segments = coalesce(command -> 'segments', entry.segments),
        updated_at = now()
      where entry.id = target.id
      returning * into target;
      return to_jsonb(target);
    end if;
  else
    raise exception 'Unsupported time-entry action: %', action;
  end if;

  insert into public.time_entry_events (
    id, time_entry_id, client_entry_id, employee_id, event_type,
    captured_at, received_at, source, metadata
  ) values (
    extensions.gen_random_uuid(),
    target.id,
    target.client_entry_id,
    target.employee_id,
    event_name,
    coalesce(nullif(command ->> 'captured_at', '')::timestamptz, now()),
    now(),
    coalesce(nullif(command ->> 'source', ''), 'app'),
    jsonb_build_object('command', command - 'segments')
  );

  if action = 'delete' then return 'true'::jsonb; end if;
  return to_jsonb(target);
end
$function$;

CREATE OR REPLACE FUNCTION private.render_placeholders(template text, vals jsonb)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  item record;
  result text := template;
begin
  if result is null or strpos(result, '{{') = 0 then
    return result;
  end if;
  for item in select key, value from jsonb_each_text(coalesce(vals, '{}'::jsonb)) loop
    result := replace(result, '{{' || item.key || '}}', coalesce(item.value, ''));
  end loop;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.require_bulk_manager(requested_records uuid[], requested_contacts uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change deals and jobs.' using errcode = '42501';
  end if;
  if coalesce(cardinality(requested_records), 0) + coalesce(cardinality(requested_contacts), 0) > 1000 then
    raise exception 'Choose up to 1,000 at a time.' using errcode = '22023';
  end if;
  perform private.set_acting_org(company);
  return company;
end
$function$;

CREATE OR REPLACE FUNCTION private.require_open_job(requested_job uuid)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result public.jobs%rowtype;
begin
  select * into result from public.jobs where id = requested_job for update;
  if not found then
    raise exception 'Job not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(result.org_id) then
    raise exception 'Only managers can bill jobs.' using errcode = '42501';
  end if;
  if public.is_historical_job_accounting_locked(requested_job) then
    raise exception 'This job is locked by the June 1, 2026 accounting cutoff.' using errcode = '22023';
  end if;
  perform private.set_acting_org(result.org_id);
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.require_project_manager(requested_project uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.org_of_project(requested_project);
begin
  if company is null then
    raise exception 'Deal or job not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can change deals and jobs.' using errcode = '42501';
  end if;
  perform private.set_acting_org(company);
  return company;
end
$function$;

CREATE OR REPLACE FUNCTION private.sample_placeholder_values(company uuid, base_url text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'first_name', 'Alex', 'last_name', 'Martin', 'full_name', 'Alex Martin', 'name', 'Alex Martin',
    'company', o.name, 'company_phone', coalesce(o.phone, ''),
    'salesperson_name', coalesce(btrim(e.full_name), ''), 'salesperson_phone', coalesce(btrim(e.phone), ''),
    'project_address', '123 Main Street',
    'appointment_date', to_char((now() at time zone coalesce(o.timezone, 'America/Toronto'))::date + 2, 'FMDay, FMMonth FMDD'),
    'appointment_time', '10:00 AM',
    'review_link', coalesce(o.settings #>> '{reviews,link}', ''),
    'portal_link', site || '/portal/example',
    'proposal_link', site || '/p/example',
    'document_link', site || '/p/example')
  from public.organizations o
  cross join (select coalesce(nullif(rtrim(btrim(base_url), '/'), ''), nullif(current_setting('app.settings.site_url', true), '')) as site) s
  left join public.employees e on e.id = auth.uid()
  where o.id = company
$function$;

CREATE OR REPLACE FUNCTION private.save_calculator_rates__unscoped(requested_rates jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_manager() then raise exception 'Manager access required'; end if;
  update public.app_config
  set
    settings = settings || jsonb_build_object('calculator_rates', coalesce(requested_rates, '{}'::jsonb)),
    updated_at = now()
  where id = 'default';
  return requested_rates;
end
$function$;

CREATE OR REPLACE FUNCTION private.save_job_budget__unscoped(requested_job_id uuid, requested_budget_minutes integer, requested_hourly_rate_cents integer DEFAULT NULL::integer, requested_amount_including_tax_cents bigint DEFAULT NULL::bigint, requested_notes text DEFAULT NULL::text)
 RETURNS job_budgets
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  current_budget public.job_budgets%rowtype;
  previous_budget public.job_budgets%rowtype;
  result public.job_budgets%rowtype;
  next_version integer;
begin
  if not private.is_manager() then raise exception 'Manager access required'; end if;

  perform private.ensure_default_job_budget(
    requested_job_id,
    requested_amount_including_tax_cents
  );

  select * into current_budget
  from public.job_budgets budget
  where budget.job_id = requested_job_id
    and budget.source = 'manual'
    and budget.status in ('active', 'closed')
  order by
    (budget.status = 'active') desc,
    budget.version desc,
    budget.updated_at desc
  limit 1
  for update;

  if found then
    update public.job_budgets budget
    set
      budget_minutes = coalesce(requested_budget_minutes, budget.budget_minutes),
      calculated_minutes = case
        when requested_budget_minutes is not null then requested_budget_minutes
        else budget.calculated_minutes
      end,
      hourly_rate_cents = coalesce(requested_hourly_rate_cents, budget.hourly_rate_cents),
      amount_including_tax_cents = coalesce(
        requested_amount_including_tax_cents,
        budget.amount_including_tax_cents
      ),
      notes = coalesce(requested_notes, budget.notes),
      metadata = case
        when requested_budget_minutes is null then budget.metadata
        else (
          coalesce(budget.metadata, '{}'::jsonb)
          - 'formula_allocation_percent'
          - 'formula_hourly_rate_cents'
          - 'formula_amount_cents'
          - 'formula_updated_at'
        ) || jsonb_build_object(
          'budget_minutes_source', 'explicit',
          'budget_minutes_updated_at', now()
        )
      end,
      updated_at = now()
    where budget.id = current_budget.id
    returning * into result;
  else
    select * into previous_budget
    from public.job_budgets budget
    where budget.job_id = requested_job_id
      and budget.source in ('project_budget', 'published_labour_budget')
      and budget.status in ('active', 'closed')
    order by
      (budget.status = 'active') desc,
      (budget.source = 'project_budget') desc,
      budget.version desc,
      budget.updated_at desc,
      budget.id
    limit 1
    for update;

    if found and previous_budget.status = 'active' then
      update public.job_budgets budget
      set
        status = 'superseded',
        updated_at = now()
      where budget.id = previous_budget.id;
    end if;

    select coalesce(max(budget.version), 0) + 1 into next_version
    from public.job_budgets budget
    where budget.job_id = requested_job_id;

    insert into public.job_budgets (
      id, job_id, quote_id, version, status, budget_minutes,
      calculated_minutes, hourly_rate_cents, amount_including_tax_cents,
      labour_allocation_percent, actual_labour_cost_cents,
      instructions, notes, closed_at, closed_by, source, metadata,
      created_at, updated_at
    )
    select
      extensions.gen_random_uuid(),
      job.id,
      job.accepted_quote_id,
      next_version,
      coalesce(previous_budget.status, 'active'),
      coalesce(requested_budget_minutes, previous_budget.budget_minutes),
      coalesce(requested_budget_minutes, previous_budget.calculated_minutes),
      coalesce(requested_hourly_rate_cents, previous_budget.hourly_rate_cents),
      coalesce(
        requested_amount_including_tax_cents,
        previous_budget.amount_including_tax_cents
      ),
      coalesce(previous_budget.labour_allocation_percent,
      (select s.cost_target_percent from public.jobs j
         cross join lateral private.labour_budget_settings(j.org_id) s
        where j.id = requested_job_id)),
      previous_budget.actual_labour_cost_cents,
      previous_budget.instructions,
      coalesce(requested_notes, previous_budget.notes),
      previous_budget.closed_at,
      previous_budget.closed_by,
      'manual',
      coalesce(previous_budget.metadata, '{}'::jsonb)
        || jsonb_build_object('copied_from_budget_id', previous_budget.id)
        || case
          when requested_budget_minutes is null then '{}'::jsonb
          else jsonb_build_object(
            'budget_minutes_source', 'explicit',
            'budget_minutes_updated_at', now()
          )
        end,
      now(),
      now()
    from public.jobs job
    where job.id = requested_job_id
    returning * into result;

    if not found then raise exception 'Job not found'; end if;
  end if;

  if requested_amount_including_tax_cents is not null then
    update public.jobs
    set contract_amount_cents = requested_amount_including_tax_cents,
        updated_at = now()
    where id = requested_job_id;
  end if;

  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.save_job_task__unscoped(requested_job_id uuid, requested_task_id uuid, requested_title text, requested_notes text DEFAULT NULL::text, requested_budget_minutes integer DEFAULT NULL::integer, requested_sort_order integer DEFAULT 0)
 RETURNS job_tasks
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result public.job_tasks%rowtype;
begin
  if not private.is_manager() then raise exception 'Manager access required'; end if;
  if nullif(btrim(requested_title), '') is null then raise exception 'Task title is required'; end if;

  if requested_task_id is not null then
    update public.job_tasks task
    set
      title = btrim(requested_title),
      notes = requested_notes,
      budget_minutes = requested_budget_minutes,
      sort_order = requested_sort_order,
      versions = task.versions || jsonb_build_array(
        jsonb_build_object(
          'changed_at', now(),
          'changed_by', auth.uid(),
          'title', task.title,
          'notes', task.notes,
          'budget_minutes', task.budget_minutes,
          'sort_order', task.sort_order
        )
      ),
      updated_at = now()
    where task.id = requested_task_id
      and task.job_id = requested_job_id
    returning * into result;
    if not found then raise exception 'Task not found'; end if;
  else
    insert into public.job_tasks (
      id, job_id, source_kind, source_item_id, title, notes,
      budget_minutes, sort_order, status, versions, metadata,
      created_at, updated_at
    ) values (
      extensions.gen_random_uuid(),
      requested_job_id,
      'manual',
      extensions.gen_random_uuid()::text,
      btrim(requested_title),
      requested_notes,
      requested_budget_minutes,
      requested_sort_order,
      'pending',
      '[]'::jsonb,
      jsonb_build_object('created_by', auth.uid()),
      now(),
      now()
    )
    returning * into result;
  end if;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.save_photo_annotations(requested_project_id uuid, requested_media_id uuid, expected_revision text, requested_revision uuid, requested_document jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(coalesce(
    (select org_id from public.job_media where id = requested_media_id),
    private.org_of_project(requested_project_id)));
  return private.save_photo_annotations__unscoped(
    requested_project_id, requested_media_id, expected_revision,
    requested_revision, requested_document);
end
$function$;

CREATE OR REPLACE FUNCTION private.save_photo_annotations__unscoped(requested_project_id uuid, requested_media_id uuid, expected_revision text, requested_revision uuid, requested_document jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare media public.job_media%rowtype; current_revision text;
begin
  if auth.uid() is null or not private.acting_member() then raise exception 'Only active members can edit annotations.' using errcode='42501'; end if;
  if requested_revision is null or not private.valid_photo_annotations(requested_document) then raise exception 'Invalid annotations.' using errcode='22023'; end if;
  select * into media from public.job_media where id=requested_media_id
    and (job_id=requested_project_id or lead_id=requested_project_id) for update;
  if not found or media.media_type<>'image' or media.source_metadata->>'photo_trashed_at' is not null then
    raise exception 'Photo unavailable.' using errcode='P0002';
  end if;
  if not private.is_manager() and media.uploaded_by is distinct from auth.uid() then
    raise exception 'Only managers can edit photos taken by someone else.' using errcode='42501';
  end if;
  current_revision:=media.source_metadata->>'annotation_revision';
  if current_revision=requested_revision::text and media.source_metadata->'annotations'=requested_document then
    return jsonb_build_object('revision',current_revision,'document',requested_document);
  end if;
  if current_revision is distinct from expected_revision or current_revision=requested_revision::text
     or exists(select 1 from private.photo_annotation_history h where h.media_id=media.id and h.revision=requested_revision) then
    raise exception 'Annotations changed elsewhere. Reload before saving.' using errcode='PT409';
  end if;
  insert into private.photo_annotation_history(media_id,revision,previous_revision,document,actor_id)
    values(media.id,requested_revision,current_revision,requested_document,auth.uid());
  update public.job_media set source_metadata=source_metadata||jsonb_build_object(
    'annotations',requested_document,'annotation_revision',requested_revision,
    'annotation_edited_by',auth.uid(),'annotation_edited_at',clock_timestamp()),updated_at=clock_timestamp()
    where id=media.id;
  return jsonb_build_object('revision',requested_revision,'document',requested_document);
end;
$function$;

CREATE OR REPLACE FUNCTION private.save_project_profile__unscoped(requested_project_id uuid, requested_section text, requested_name text DEFAULT NULL::text, requested_email text DEFAULT NULL::text, requested_phone text DEFAULT NULL::text, requested_address text DEFAULT NULL::text, requested_customer_notes text DEFAULT NULL::text, requested_description text DEFAULT NULL::text, requested_project_notes text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  target_kind text;
  target_job_id uuid;
  target_lead_id uuid;
  target_contact_id uuid;
  job_contact_id uuid;
  lead_contact_id uuid;
  clean_name text := nullif(btrim(requested_name), '');
  clean_email text := nullif(btrim(requested_email), '');
  clean_phone text := nullif(btrim(requested_phone), '');
  clean_address text := nullif(btrim(requested_address), '');
  clean_customer_notes text := nullif(btrim(requested_customer_notes), '');
  clean_description text := nullif(btrim(requested_description), '');
  clean_project_notes text := nullif(btrim(requested_project_notes), '');
begin
  if not private.is_manager() then
    raise exception 'Only active managers can edit project details.'
      using errcode = '42501';
  end if;

  if requested_section not in ('contact', 'description', 'notes') then
    raise exception 'Unsupported project section.' using errcode = '22023';
  end if;

  select j.id, j.lead_id, j.contact_id
    into target_job_id, target_lead_id, job_contact_id
  from public.jobs j
  where j.id = requested_project_id;

  if found then
    target_kind := 'job';
    if target_lead_id is not null then
      select l.contact_id into lead_contact_id
      from public.leads l
      where l.id = target_lead_id;
    end if;
    target_contact_id := coalesce(job_contact_id, lead_contact_id);
  else
    select l.id, l.contact_id
      into target_lead_id, target_contact_id
    from public.leads l
    where l.id = requested_project_id;

    if not found then
      raise exception 'Project not found.' using errcode = 'P0002';
    end if;
    target_kind := 'lead';
  end if;

  if requested_section = 'contact' then
    if clean_name is null then
      raise exception 'Contact name is required.' using errcode = '22023';
    end if;

    if target_contact_id is null then
      insert into public.contacts (
        id, kind, name, email, phone, normalized_email, normalized_phone,
        metadata, created_at, updated_at
      ) values (
        gen_random_uuid(),
        'customer',
        clean_name,
        clean_email,
        clean_phone,
        case when clean_email is null then null else lower(clean_email) end,
        nullif(regexp_replace(coalesce(clean_phone, ''), '[^0-9]+', '', 'g'), ''),
        case
          when clean_customer_notes is null then '{}'::jsonb
          else jsonb_build_object('customer_notes', clean_customer_notes)
        end,
        now(),
        now()
      )
      returning id into target_contact_id;
    else
      update public.contacts c
      set
        name = clean_name,
        email = clean_email,
        phone = clean_phone,
        normalized_email = case when clean_email is null then null else lower(clean_email) end,
        normalized_phone = nullif(
          regexp_replace(coalesce(clean_phone, ''), '[^0-9]+', '', 'g'),
          ''
        ),
        metadata = case
          when clean_customer_notes is null
            then coalesce(c.metadata, '{}'::jsonb) - 'customer_notes'
          else jsonb_set(
            coalesce(c.metadata, '{}'::jsonb),
            '{customer_notes}',
            to_jsonb(clean_customer_notes),
            true
          )
        end,
        updated_at = now()
      where c.id = target_contact_id;
    end if;

    if target_lead_id is not null then
      update public.leads l
      set
        contact_id = target_contact_id,
        address = clean_address,
        city = case when clean_address is null then null else l.city end,
        province = case when clean_address is null then null else l.province end,
        postal_code = case when clean_address is null then null else l.postal_code end,
        updated_at = now()
      where l.id = target_lead_id;
    end if;

    if target_job_id is not null then
      update public.jobs j
      set
        contact_id = target_contact_id,
        formatted_address = clean_address,
        address_line_1 = clean_address,
        city = case when clean_address is null then null else j.city end,
        province = case when clean_address is null then null else j.province end,
        postal_code = case when clean_address is null then null else j.postal_code end,
        updated_at = now()
      where j.id = target_job_id;
    end if;
  elsif requested_section = 'description' then
    if target_kind = 'job' then
      update public.jobs j
      set
        metadata = case
          when clean_description is null
            then coalesce(j.metadata, '{}'::jsonb) - 'project_description'
          else jsonb_set(
            coalesce(j.metadata, '{}'::jsonb),
            '{project_description}',
            to_jsonb(clean_description),
            true
          )
        end,
        updated_at = now()
      where j.id = target_job_id;
    else
      update public.leads l
      set
        metadata = case
          when clean_description is null
            then coalesce(l.metadata, '{}'::jsonb) - 'project_description'
          else jsonb_set(
            coalesce(l.metadata, '{}'::jsonb),
            '{project_description}',
            to_jsonb(clean_description),
            true
          )
        end,
        updated_at = now()
      where l.id = target_lead_id;
    end if;
  else
    if target_kind = 'job' then
      update public.jobs j
      set
        metadata = case
          when clean_project_notes is null
            then coalesce(j.metadata, '{}'::jsonb) - 'project_notes'
          else jsonb_set(
            coalesce(j.metadata, '{}'::jsonb),
            '{project_notes}',
            to_jsonb(clean_project_notes),
            true
          )
        end,
        updated_at = now()
      where j.id = target_job_id;
    else
      update public.leads l
      set
        metadata = case
          when clean_project_notes is null
            then coalesce(l.metadata, '{}'::jsonb) - 'project_notes'
          else jsonb_set(
            coalesce(l.metadata, '{}'::jsonb),
            '{project_notes}',
            to_jsonb(clean_project_notes),
            true
          )
        end,
        updated_at = now()
      where l.id = target_lead_id;
    end if;
  end if;

  return true;
end;
$function$;

CREATE OR REPLACE FUNCTION private.seed_new_company_pipelines()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.seed_pipeline_stages(new.id);
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.seed_pipeline_stages(company uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.pipeline_stages (org_id, pipeline, name, position, record_status, is_closed)
  select company, s.pipeline, s.name, s.position, s.record_status, s.is_closed
  from (values
    ('sales', 'Cold Leads', 1, 'new', false),
    ('sales', 'Warm Leads', 2, 'contacted', false),
    ('sales', 'Rejected Lead', 3, 'lost', true),
    ('sales', 'Estimate Requested', 4, 'contacted', false),
    ('sales', 'Estimate Scheduled', 5, 'estimate_scheduled', false),
    ('sales', 'In Draft', 6, 'estimated', false),
    ('sales', 'Proposal(s) Sent', 7, 'proposal_sent', false),
    ('sales', 'Proposal On Hold (0-1 month)', 8, 'proposal_sent', false),
    ('sales', 'Proposal On Hold (1-6months)', 9, 'proposal_sent', false),
    ('sales', 'Proposal(s) Rejected', 10, 'lost', true),
    ('jobs', 'Project Accepted', 1, 'scheduled', false),
    ('jobs', 'Pending Schedule', 2, 'scheduled', false),
    ('jobs', 'Project Scheduled', 3, 'scheduled', false),
    ('jobs', 'Project In Progress', 4, 'active', false),
    ('jobs', 'Work Finished', 5, 'completed', false),
    ('jobs', 'Review Request', 6, 'completed', false),
    ('jobs', 'Project Complete', 7, 'completed', true)
  ) as s(pipeline, name, position, record_status, is_closed)
  on conflict (org_id, pipeline, name) do nothing
$function$;

CREATE OR REPLACE FUNCTION private.sees_appointment(viewer uuid, company uuid, assignee uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select assignee = viewer or exists (
    select 1 from public.org_members m
    where m.org_id = company and m.user_id = viewer and m.is_active and m.role in ('owner', 'admin', 'manager'))
$function$;

CREATE OR REPLACE FUNCTION private.send_messages_now()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  base text;
  secret text;
begin
  if not exists (select 1 from inserted where status = 'queued' and scheduled_for <= now()) then
    return null;
  end if;
  select decrypted_secret into base from vault.decrypted_secrets where name = 'project_url' limit 1;
  select decrypted_secret into secret from vault.decrypted_secrets where name = 'messages_cron_secret' limit 1;
  if base is null or secret is null then
    return null;
  end if;
  perform net.http_post(
    url := base || '/functions/v1/send-messages',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || secret),
    body := '{}'::jsonb);
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.set_acting_org(requested_org_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  context_org text := nullif(current_setting('serviceflow.org_id', true), '');
begin
  if requested_org_id is null then
    return;
  end if;
  if context_org is not null and context_org::uuid <> requested_org_id then
    raise exception 'This action spans two companies.' using errcode = '42501';
  end if;
  if auth.uid() is not null and not private.is_org_member(requested_org_id) then
    raise exception 'You do not have access to this company.' using errcode = '42501';
  end if;
  perform set_config('serviceflow.org_id', requested_org_id::text, true);
end
$function$;

CREATE OR REPLACE FUNCTION private.set_lead_channel()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT'
    or new.source is distinct from old.source
    or new.normalized_channel = 'unknown' then
    new.normalized_channel := private.normalize_lead_channel(new.source);
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.set_job_assignment__unscoped(requested_job_id uuid, requested_employee_id uuid, requested_active boolean)
 RETURNS job_assignments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result public.job_assignments%rowtype;
begin
  if not private.is_manager() then raise exception 'Manager access required'; end if;
  insert into public.job_assignments (
    id, job_id, employee_id, status, assigned_by, created_at, updated_at
  ) values (
    extensions.gen_random_uuid(),
    requested_job_id,
    requested_employee_id,
    case when requested_active then 'active' else 'inactive' end,
    auth.uid(),
    now(),
    now()
  )
  on conflict (job_id, employee_id) do update set
    status = excluded.status,
    assigned_by = auth.uid(),
    updated_at = now()
  returning * into result;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.set_job_status__unscoped(requested_job_id uuid, requested_status text)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  current_budget public.job_budgets%rowtype;
  result public.jobs%rowtype;
  next_version integer;
begin
  if not private.is_manager() then raise exception 'Manager access required'; end if;
  if requested_status not in ('scheduled', 'active', 'completed', 'cancelled', 'archived') then
    raise exception 'Invalid job status';
  end if;

  update public.jobs
  set
    status = requested_status,
    completed_on = case
      when requested_status = 'completed' then coalesce(completed_on, current_date)
      else completed_on
    end,
    archived_at = case
      when requested_status = 'archived' then coalesce(archived_at, now())
      else archived_at
    end,
    updated_at = now()
  where id = requested_job_id
  returning * into result;

  if not found then raise exception 'Job not found'; end if;

  if requested_status in ('active', 'completed') then
    select * into current_budget
    from public.job_budgets budget
    where budget.job_id = requested_job_id
      and budget.source in ('manual', 'project_budget')
      and budget.status in ('active', 'closed')
    order by
      budget.updated_at desc,
      (budget.source = 'manual') desc,
      budget.version desc
    limit 1
    for update;

    if found then
      update public.job_budgets budget
      set
        status = case when requested_status = 'completed' then 'closed' else 'active' end,
        closed_at = case
          when requested_status = 'completed' then coalesce(budget.closed_at, now())
          else null
        end,
        closed_by = case
          when requested_status = 'completed' then coalesce(budget.closed_by, auth.uid())
          else null
        end,
        updated_at = now()
      where budget.id = current_budget.id;
    else
      select coalesce(max(budget.version), 0) + 1 into next_version
      from public.job_budgets budget
      where budget.job_id = requested_job_id
        and budget.source = 'manual';

      insert into public.job_budgets (
        id, job_id, quote_id, version, status,
        amount_including_tax_cents, closed_at, closed_by,
        source, metadata, created_at, updated_at
      ) values (
        extensions.gen_random_uuid(),
        result.id,
        result.accepted_quote_id,
        next_version,
        case when requested_status = 'completed' then 'closed' else 'active' end,
        nullif(result.contract_amount_cents, 0),
        case when requested_status = 'completed' then now() else null end,
        case when requested_status = 'completed' then auth.uid() else null end,
        'manual',
        jsonb_build_object('created_by', 'set_job_status'),
        now(),
        now()
      );
    end if;
  end if;

  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.set_job_task_status__unscoped(requested_task_id uuid, requested_status text)
 RETURNS job_tasks
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor_id uuid := auth.uid();
  result public.job_tasks%rowtype;
begin
  if actor_id is null then raise exception 'Authentication required'; end if;
  if requested_status not in ('pending', 'in_progress', 'completed', 'cancelled') then
    raise exception 'Invalid task status';
  end if;
  if not exists (
    select 1
    from public.job_tasks task
    where task.id = requested_task_id
      and (
        private.is_manager()
        or exists (
          select 1
          from public.job_assignments assignment
          where assignment.job_id = task.job_id
            and assignment.employee_id = actor_id
            and assignment.status = 'active'
        )
      )
  ) then
    raise exception 'Task access denied';
  end if;
  update public.job_tasks task
  set
    status = requested_status,
    completed_by = case when requested_status = 'completed' then actor_id else null end,
    completed_at = case when requested_status = 'completed' then now() else null end,
    updated_at = now()
  where task.id = requested_task_id
  returning * into result;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION private.set_photo_trash(requested_project_id uuid, requested_media_id uuid, requested_trashed boolean, expected_revision text, requested_revision uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(coalesce(
    (select org_id from public.job_media where id = requested_media_id),
    private.org_of_project(requested_project_id)));
  return private.set_photo_trash__unscoped(
    requested_project_id, requested_media_id, requested_trashed,
    expected_revision, requested_revision);
end
$function$;

CREATE OR REPLACE FUNCTION private.set_photo_trash__unscoped(requested_project_id uuid, requested_media_id uuid, requested_trashed boolean, expected_revision text, requested_revision uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  media public.job_media%rowtype;
  actor uuid := auth.uid();
  manager boolean := private.is_manager();
  current_revision text;
begin
  if actor is null or requested_trashed is null or requested_revision is null then
    raise exception 'Not permitted.' using errcode='42501';
  end if;
  select * into media from public.job_media
  where id=requested_media_id
    and (job_id=requested_project_id or lead_id=requested_project_id)
  for update;
  if not found then raise exception 'Photo not found.' using errcode='P0002'; end if;
  if not manager and (not requested_trashed or media.uploaded_by is distinct from actor
    or not private.acting_member()) then
    raise exception 'Not permitted.' using errcode='42501';
  end if;
  current_revision:=media.source_metadata->>'photo_trash_revision';
  if current_revision=requested_revision::text
    and (media.source_metadata->>'photo_trashed_at' is not null)=requested_trashed then
    return media.source_metadata;
  end if;
  if current_revision is distinct from expected_revision
     or current_revision=requested_revision::text then
    raise exception 'Photo changed elsewhere. Reload before continuing.' using errcode='PT409';
  end if;
  update public.job_media set source_metadata=source_metadata || jsonb_build_object(
    'photo_trashed_at',case when requested_trashed then clock_timestamp() else null end,
    'photo_trashed_by',case when requested_trashed then actor else null end,
    'photo_trash_revision',requested_revision,
    'photo_trash_changed_by',actor,'photo_trash_changed_at',clock_timestamp()),
    updated_at=clock_timestamp()
  where id=media.id returning source_metadata into media.source_metadata;
  return media.source_metadata;
end;
$function$;

CREATE OR REPLACE FUNCTION private.stored_message_preview(m conversation_messages)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when m.channel = 'call' then private.call_preview(m.direction, m.call)
    else private.message_preview(m.body, m.subject, jsonb_array_length(m.attachments) > 0) end
$function$;

CREATE OR REPLACE FUNCTION private.sync_drips(target_record uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  current_stage uuid := private.current_pipeline_stage(target_record);
  latest public.drip_enrollments%rowtype;
  stage public.pipeline_stages%rowtype;
  enrollment uuid;
begin
  select * into latest from public.drip_enrollments
  where record_id = target_record and left_at is null
  order by entered_at desc limit 1
  for update;
  if found then
    if latest.stage_id is not distinct from current_stage then
      return;
    end if;
    update public.drip_enrollments set left_at = now() where id = latest.id;
    update public.outbound_messages set status = 'cancelled', error = 'Left the stage before sending.'
    where enrollment_id = latest.id and status = 'queued';
  end if;
  if current_stage is null
    or exists (select 1 from public.deal_settings where record_id = target_record and drips_paused) then
    return;
  end if;
  select * into stage from public.pipeline_stages where id = current_stage;
  if not stage.drips_enabled
    or not exists (select 1 from public.drip_steps where stage_id = stage.id and is_enabled) then
    return;
  end if;
  insert into public.drip_enrollments (org_id, record_id, stage_id)
  values (stage.org_id, target_record, stage.id)
  returning id into enrollment;
  insert into public.outbound_messages (
    org_id, record_id, contact_id, enrollment_id, drip_step_id, channel, subject, body,
    scheduled_for, created_by)
  select stage.org_id, target_record,
    coalesce((select contact_id from public.leads where id = target_record),
      (select contact_id from public.jobs where id = target_record)),
    enrollment, s.id, s.channel, s.subject, s.body,
    now() + make_interval(mins => s.delay_minutes), null
  from public.drip_steps s
  where s.stage_id = stage.id and s.is_enabled;
end
$function$;

CREATE OR REPLACE FUNCTION private.sync_drips_after_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  row_data jsonb := to_jsonb(new);
  target_record uuid := coalesce(row_data ->> 'record_id', row_data ->> 'id')::uuid;
begin
  if exists (select 1 from public.pipeline_stages
      where org_id = (row_data ->> 'org_id')::uuid and drips_enabled)
    or exists (select 1 from public.drip_enrollments where record_id = target_record and left_at is null) then
    begin
      perform private.sync_drips(target_record);
    exception when others then
      raise warning 'Drip sync failed for %: %', target_record, sqlerrm;
    end;
  end if;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.task_template_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'INSERT' then
    new.org_id := coalesce(new.org_id, private.web_org_id());
  else
    if new.org_id <> old.org_id then
      raise exception 'Templates stay with their company.' using errcode = '42501';
    end if;
    new.updated_at := now();
  end if;
  return new;
end
$function$;

CREATE OR REPLACE FUNCTION private.thread(company uuid, requested_conversation uuid, requested_contact uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'id', v.id,
    'orgId', company,
    'isUnread', coalesce(v.is_unread, false),
    'handle', v.handle,
    'name', v.name,
    'contact', case when ct.id is not null then jsonb_build_object(
      'id', ct.id, 'name', ct.name, 'email', nullif(btrim(ct.email), ''), 'phone', nullif(btrim(ct.phone), '')) end,
    'record', (select jsonb_build_object('id', d.id, 'kind', d.kind, 'name', d.name)
      from public.project_directory d where d.id = private.latest_record_for_contact(ct.id)),
    'optOuts', coalesce((select jsonb_agg(jsonb_build_object('channel', oo.channel, 'category', oo.category))
      from public.message_opt_outs oo where oo.contact_id = ct.id), '[]'::jsonb),
    'quoConnected', exists (select 1 from private.org_messaging s
      where s.org_id = company and s.quo_api_key is not null and s.quo_from_number is not null),
    'messages', private.thread_items(company, ct.id, v.id))
  from (select requested_conversation as wanted, requested_contact as wanted_contact) w
  left join public.conversations v on v.id = w.wanted
    or (w.wanted is null and v.org_id = company and v.contact_id = w.wanted_contact)
  left join public.contacts ct on ct.id = coalesce(v.contact_id, w.wanted_contact)
$function$;

CREATE OR REPLACE FUNCTION private.thread_items(company uuid, requested_contact uuid, requested_conversation uuid, requested_before timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(item order by at, id), '[]'::jsonb)
  from (
    select * from (
      select cm.id, cm.received_at as at, jsonb_build_object(
          'id', cm.id, 'direction', cm.direction, 'channel', cm.channel, 'subject', cm.subject,
          'body', cm.body, 'attachments', cm.attachments, 'at', cm.received_at,
          'status', case when cm.direction = 'inbound' then 'received' else 'sent' end,
          'kind', case when cm.direction = 'outbound' and cm.channel <> 'call' then 'quo' end,
          'error', null, 'deliveredAt', null, 'authorName', null,
          'from', cm.from_address, 'to', cm.to_address,
          -- Quo's call id, to fetch its recording or voicemail.
          'call', case when cm.channel = 'call'
            then coalesce(cm.call, '{}'::jsonb) || jsonb_build_object('id', cm.provider_message_id) end) as item
      from public.conversation_messages cm
      where requested_conversation is not null and cm.conversation_id = requested_conversation
        and (requested_before is null or cm.received_at < requested_before)
      union all
      select m.id, coalesce(m.sent_at, m.scheduled_for), jsonb_build_object(
          'id', m.id, 'direction', 'outbound', 'channel', m.channel,
          'subject', private.fill_placeholders(m.subject, c.name, o.name, o.phone),
          'body', private.fill_placeholders(m.body, c.name, o.name, o.phone),
          'attachments', m.attachments, 'at', coalesce(m.sent_at, m.scheduled_for),
          'status', m.status, 'kind', private.message_kind(m), 'error', m.error,
          'deliveredAt', m.delivered_at, 'authorName', e.full_name,
          'from', null, 'to', coalesce(m.to_override, case m.channel when 'email' then c.email else c.phone end),
          'call', null)
      from public.outbound_messages m
      join public.organizations o on o.id = m.org_id
      left join public.contacts c on c.id = m.contact_id
      left join public.employees e on e.id = m.created_by
      where m.org_id = company and m.status <> 'cancelled'
        and m.scheduled_for <= now() + interval '5 minutes'
        and (requested_before is null or coalesce(m.sent_at, m.scheduled_for) < requested_before)
        and ((requested_contact is not null and m.contact_id = requested_contact and m.to_override is null)
          or (requested_conversation is not null and m.conversation_id = requested_conversation))
    ) everything
    order by at desc, id
    limit 300
  ) recent
$function$;

CREATE OR REPLACE FUNCTION private.touch_conversation(requested_conversation uuid, requested_channel text, requested_direction text, requested_preview text, requested_at timestamp with time zone, requested_unread boolean)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.conversations set
    last_message_preview = case when requested_at >= coalesce(last_message_at, '-infinity')
      then requested_preview else last_message_preview end,
    last_message_channel = case when requested_at >= coalesce(last_message_at, '-infinity')
      then requested_channel else last_message_channel end,
    last_message_direction = case when requested_at >= coalesce(last_message_at, '-infinity')
      then requested_direction else last_message_direction end,
    last_message_at = greatest(coalesce(last_message_at, requested_at), requested_at),
    is_unread = coalesce(requested_unread, is_unread)
  where id = requested_conversation
$function$;

CREATE OR REPLACE FUNCTION private.try_timestamptz(value text)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
begin
  return value::timestamptz;
exception when others then
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.try_uuid(value text)
 RETURNS uuid
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case
    when value ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then value::uuid
  end
$function$;

CREATE OR REPLACE FUNCTION private.update_customer_contact__unscoped(contact_id uuid, expected_updated_at timestamp with time zone, contact_name text, contact_email text, contact_phone text, contact_address text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  email_value text := nullif(lower(btrim(contact_email)), '');
  phone_value text := nullif(btrim(contact_phone), '');
  saved_id uuid;
begin
  if not private.is_manager() then
    raise exception 'Admin or manager access required' using errcode = '42501';
  end if;
  if nullif(btrim(contact_name), '') is null or length(btrim(contact_name)) > 160 then
    raise exception 'Enter a name of 160 characters or fewer';
  end if;
  if length(email_value) > 320 or (email_value is not null and email_value !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$') then
    raise exception 'Enter a valid email address';
  end if;
  if length(phone_value) > 60 or length(btrim(contact_address)) > 500 then
    raise exception 'Phone or address is too long';
  end if;
  update public.contacts c set
    name = btrim(contact_name), email = email_value, phone = phone_value,
    normalized_email = email_value,
    normalized_phone = nullif(regexp_replace(phone_value, '[^0-9]', '', 'g'), ''),
    metadata = coalesce(c.metadata, '{}'::jsonb) || jsonb_build_object('address', nullif(btrim(contact_address), '')),
    updated_at = clock_timestamp()
  where c.id = contact_id and c.kind = 'customer' and c.updated_at = expected_updated_at
  returning c.id into saved_id;
  if saved_id is null then
    raise exception 'Customer changed or is unavailable. Review the latest details and try again.';
  end if;
  return saved_id;
end;
$function$;

CREATE OR REPLACE FUNCTION private.upsert_quo_call(company uuid, conversation uuid, record uuid, requested_call jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  provider_id text := nullif(btrim(requested_call ->> 'id'), '');
  details jsonb := jsonb_strip_nulls(jsonb_build_object(
    'status', nullif(btrim(requested_call ->> 'status'), ''),
    'duration', case when jsonb_typeof(requested_call -> 'duration') = 'number'
      then greatest(round((requested_call ->> 'duration')::numeric), 0)::integer end,
    'answered', case when jsonb_typeof(requested_call -> 'answered') = 'boolean' then (requested_call ->> 'answered')::boolean end,
    'recorded', case when (requested_call ->> 'recorded') = 'true' then true end,
    'voicemail', case when jsonb_typeof(requested_call -> 'voicemail') = 'object' then requested_call -> 'voicemail' end));
  transcript text := left(nullif(btrim(requested_call #>> '{voicemail,transcript}'), ''), 20000);
begin
  if provider_id is null then
    return false;
  end if;
  update public.conversation_messages set
    call = coalesce(call, '{}'::jsonb) || details,
    body = coalesce(transcript, body)
  where org_id = company and channel = 'call' and provider_message_id = provider_id;
  if found then
    return false;
  end if;
  insert into public.conversation_messages (
    org_id, conversation_id, direction, channel, from_address, to_address, body, record_id,
    provider_message_id, received_at, call)
  values (
    company, conversation, case when requested_call ->> 'direction' = 'incoming' then 'inbound' else 'outbound' end,
    'call', nullif(btrim(requested_call ->> 'from'), ''), nullif(btrim(requested_call ->> 'to'), ''),
    coalesce(transcript, ''), record, provider_id,
    least(coalesce(private.try_timestamptz(requested_call ->> 'createdAt'), now()), now()), details)
  on conflict (org_id, channel, provider_message_id) where provider_message_id is not null do nothing;
  return found;
end
$function$;

CREATE OR REPLACE FUNCTION private.valid_photo_annotations(document jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare shape jsonb; point jsonb; ids text[] := '{}'; kind text; count_points integer;
begin
  if document is null or jsonb_typeof(document)<>'object' or octet_length(document::text)>262144 then return false; end if;
  if document->'version' is distinct from '1'::jsonb or jsonb_typeof(document->'shapes') is distinct from 'array'
     or exists(select 1 from jsonb_object_keys(document) k where k not in ('version','shapes')) then return false; end if;
  if jsonb_array_length(document->'shapes')>200 then return false; end if;
  for shape in select value from jsonb_array_elements(document->'shapes') loop
    if jsonb_typeof(shape)<>'object' then return false; end if;
    if exists(select 1 from jsonb_object_keys(shape) k where k not in ('id','type','points','color','width','text','fontSize')) then return false; end if;
    if coalesce(shape->>'id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or (shape->>'id')=any(ids) then return false; end if;
    ids:=array_append(ids,shape->>'id');
    kind:=shape->>'type';
    if kind is null or kind not in ('arrow','line','rectangle','ellipse','draw','text') then return false; end if;
    if coalesce(shape->>'color','') !~ '^#[0-9a-fA-F]{6}$' then return false; end if;
    if jsonb_typeof(shape->'width') is distinct from 'number' then return false; end if;
    if (shape->>'width')::numeric<0.001 or (shape->>'width')::numeric>0.05 then return false; end if;
    if jsonb_typeof(shape->'points') is distinct from 'array' then return false; end if;
    count_points:=jsonb_array_length(shape->'points');
    if (kind='text' and count_points<>1) or (kind='draw' and (count_points<2 or count_points>2000))
       or (kind not in ('text','draw') and count_points<>2) then return false; end if;
    for point in select value from jsonb_array_elements(shape->'points') loop
      if jsonb_typeof(point)<>'object' then return false; end if;
      if jsonb_typeof(point->'x') is distinct from 'number' or jsonb_typeof(point->'y') is distinct from 'number'
         or exists(select 1 from jsonb_object_keys(point) k where k not in ('x','y')) then return false; end if;
      if (point->>'x')::numeric<0 or (point->>'x')::numeric>1 or (point->>'y')::numeric<0 or (point->>'y')::numeric>1 then return false; end if;
    end loop;
    if kind='text' then
      if jsonb_typeof(shape->'text') is distinct from 'string' or length(shape->>'text') not between 1 and 1000
         or jsonb_typeof(shape->'fontSize') is distinct from 'number' then return false; end if;
      if (shape->>'fontSize')::numeric<0.01 or (shape->>'fontSize')::numeric>0.2 then return false; end if;
    elsif shape ? 'text' or shape ? 'fontSize' then return false;
    end if;
  end loop;
  return true;
end;
$function$;

CREATE OR REPLACE FUNCTION private.valid_signature_image(image text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(
    image ~ '^data:image/png;base64,[A-Za-z0-9+/]+={0,2}$' and char_length(image) between 200 and 300000,
    false)
$function$;

CREATE OR REPLACE FUNCTION private.web_org_id()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(
    nullif(current_setting('serviceflow.org_id', true), '')::uuid,
    private.home_org_id(),
    private.acting_org_id())
$function$;

CREATE OR REPLACE FUNCTION private.workflow_appointment_booked()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.status = 'scheduled' and new.project_id is not null then
    update public.workflow_cards set stage = 'booked', suggestion = null, suggested_at = null, updated_at = now()
    where lead_id = new.project_id and stage in ('communication', 'new', 'waiting', 'needs_you');
  end if;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_conversations(card workflow_cards)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(distinct x.id), '{}')
  from (
    select card.conversation_id as id where card.conversation_id is not null
    union
    select cv.id from public.conversations cv
    join public.leads l on l.contact_id = cv.contact_id
    where l.id = card.lead_id and cv.org_id = card.org_id) x
$function$;

CREATE OR REPLACE FUNCTION private.workflow_follow_up_time(company uuid, suggestion jsonb)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  picked timestamptz;
begin
  begin
    picked := nullif(suggestion ->> 'followUpAt', '')::timestamptz;
  exception when others then
    picked := null;
  end;
  if picked is null or picked < now() + interval '30 minutes' or picked > now() + interval '200 days' then
    return private.workflow_next_morning(company);
  end if;
  return picked;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_follow_ups_due()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  card public.workflow_cards;
  most integer;
  sent integer;
  moved integer := 0;
begin
  for card in
    select * from public.workflow_cards
    where stage = 'waiting' and follow_up_at <= now()
    for update skip locked
  loop
    most := coalesce((select s.follow_up_max from private.workflow_settings s where s.org_id = card.org_id), 3);
    sent := private.workflow_unanswered(card);
    if sent >= most then
      update public.workflow_cards set stage = 'closed', reason = format('No reply after %s texts', sent),
        follow_up_at = null, suggestion = null, suggested_at = null, updated_at = now()
      where id = card.id;
      perform private.workflow_log(card.id, card.org_id, 'closed', format('No reply after %s texts', sent));
    else
      update public.workflow_cards set stage = 'new', reason = null, suggestion = null, suggested_at = null, updated_at = now()
      where id = card.id;
      perform private.workflow_log(card.id, card.org_id, 'follow_up',
        case when sent = 0 then 'Time to follow up' else format('Time to follow up (text %s of %s)', sent + 1, most) end);
    end if;
    moved := moved + 1;
  end loop;
  return moved;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_is_team_number(company uuid, handle text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select char_length(regexp_replace(coalesce(handle, ''), '\D', '', 'g')) >= 10
    and exists (
      select 1 from public.org_members m
      join public.employees e on e.id = m.user_id
      where m.org_id = company
        and char_length(regexp_replace(coalesce(e.phone, ''), '\D', '', 'g')) >= 10
        and right(regexp_replace(e.phone, '\D', '', 'g'), 10) = right(regexp_replace(handle, '\D', '', 'g'), 10))
$function$;

CREATE OR REPLACE FUNCTION private.workflow_lead(company uuid, card workflow_cards, requested_name text, requested_address text, requested_email text, requested_request text, required boolean)
 RETURNS workflow_cards
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  customer uuid := (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id);
  deal uuid;
  entry public.pipeline_stages%rowtype;
  other public.workflow_cards%rowtype;
begin
  if card.lead_id is not null then
    return card;
  end if;
  if customer is not null then
    select l.id into deal from public.leads l
    where l.contact_id = customer and l.org_id = company and l.status in ('new', 'contacted', 'estimate_scheduled')
    order by l.created_at desc limit 1;
    if deal is null then
      deal := extensions.gen_random_uuid();
      perform set_config('serviceflow.org_id', company::text, true);
      select * into entry from public.pipeline_stages
      where org_id = company and pipeline = 'sales' and not is_closed
      order by position limit 1;
      insert into public.leads (id, contact_id, status, source, address, created_at, captured_at, metadata, org_id)
      values (deal, customer, coalesce(entry.record_status, 'new'), 'Returning customer',
        coalesce(left(nullif(btrim(requested_address), ''), 300),
          (select nullif(btrim(l.address), '') from public.leads l where l.contact_id = customer order by l.created_at desc limit 1)),
        now(), now(), jsonb_build_object('created_by', 'appointment_workflows'), company);
      if entry.id is not null then
        insert into public.pipeline_placements (record_id, org_id, stage_id, moved_by)
        values (deal, company, entry.id, auth.uid());
      end if;
      if nullif(btrim(requested_request), '') is not null then
        insert into public.project_notes (org_id, project_id, body, created_by)
        values (company, deal, left(btrim(requested_request), 4000), auth.uid());
      end if;
    end if;
  else
    if nullif(btrim(requested_name), '') is null or nullif(btrim(requested_address), '') is null then
      if required then
        raise exception 'Add their name and address first.' using errcode = '22023';
      end if;
      return card;
    end if;
    deal := (public.agent_create_lead(company, card.conversation_id, requested_name, requested_address,
      requested_email, requested_request) ->> 'leadId')::uuid;
  end if;
  select * into other from public.workflow_cards where lead_id = deal and id <> card.id;
  if found then
    delete from public.workflow_cards where id = card.id;
    update public.workflow_cards set stage = card.stage, updated_at = now() where id = other.id returning * into other;
    return other;
  end if;
  update public.workflow_cards set lead_id = deal, updated_at = now() where id = card.id returning * into card;
  return card;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_lead_arrived()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.status in ('new', 'contacted')
    and coalesce(new.metadata ->> 'created_by', '') <> 'appointment_workflows'
    and coalesce(new.captured_at, new.created_at, now()) > now() - interval '2 days' then
    insert into public.workflow_cards (org_id, lead_id, kind, stage, activity_at)
    values (new.org_id, new.id, 'lead', 'new', coalesce(new.captured_at, new.created_at))
    on conflict (lead_id) do nothing;
  end if;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_log(card uuid, company uuid, what text, about text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.workflow_events (org_id, card_id, kind, summary, actor)
  values (company, card, what, left(about, 500), case when what in ('suggested', 'needs_you') then null else auth.uid() end)
$function$;

CREATE OR REPLACE FUNCTION private.workflow_message_arrived()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype;
  what text;
  existing uuid;
begin
  if new.direction <> 'inbound' or new.channel not in ('sms', 'call', 'email') then
    return null;
  end if;
  if tg_op = 'UPDATE' and (new.call -> 'voicemail') is not distinct from (old.call -> 'voicemail') then
    return null;
  end if;
  select * into conversation from public.conversations where id = new.conversation_id;
  if private.workflow_is_team_number(conversation.org_id, coalesce(conversation.handle,
      (select c.phone from public.contacts c where c.id = conversation.contact_id))) then
    return null;
  end if;
  what := case
    when new.channel = 'sms' then 'text'
    when new.channel = 'email' then 'email'
    when jsonb_typeof(new.call -> 'voicemail') = 'object' then 'voicemail'
    when not coalesce((new.call ->> 'answered')::boolean, false) then 'missed_call'
    else 'call' end;

  select w.id into existing
  from public.workflow_cards w
  where w.org_id = conversation.org_id
    and (w.conversation_id = conversation.id
      or (conversation.contact_id is not null
        and w.lead_id in (select l.id from public.leads l where l.contact_id = conversation.contact_id)))
  order by (w.stage in ('communication', 'new', 'waiting', 'needs_you')) desc, w.activity_at desc
  limit 1;

  if existing is null then
    insert into public.workflow_cards (org_id, conversation_id, kind, stage, activity_at)
    values (conversation.org_id, conversation.id, what, 'communication', new.received_at);
  else
    update public.workflow_cards w set
      kind = case when what = 'voicemail' and w.kind in ('missed_call', 'call') then 'voicemail' else w.kind end,
      stage = case w.stage when 'waiting' then 'new' when 'booked' then 'communication' when 'closed' then 'communication' else w.stage end,
      reason = case when w.stage in ('booked', 'closed') then null else w.reason end,
      suggestion = case when w.stage = 'needs_you' then w.suggestion else null end,
      suggested_at = case when w.stage = 'needs_you' then w.suggested_at else null end,
      activity_at = greatest(w.activity_at, new.received_at),
      follow_up_at = null,
      updated_at = now()
    where w.id = existing;
  end if;
  return null;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_next_morning(company uuid)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  zone text := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  day date := (now() at time zone zone)::date + 1;
begin
  while extract(isodow from day) > 5 loop
    day := day + 1;
  end loop;
  return (day + time '10:00') at time zone zone;
end
$function$;

CREATE OR REPLACE FUNCTION private.workflow_unanswered(card workflow_cards)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  threads uuid[] := private.workflow_conversations(card);
  person uuid := coalesce(
    (select l.contact_id from public.leads l where l.id = card.lead_id),
    (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id));
  last_in timestamptz;
begin
  select max(cm.received_at) into last_in from public.conversation_messages cm
  where cm.conversation_id = any(threads) and cm.direction = 'inbound';
  return (
    select count(*) from public.outbound_messages o
    where o.org_id = card.org_id and o.channel = 'sms' and o.status not in ('cancelled', 'skipped', 'failed')
      and (o.conversation_id = any(threads) or (person is not null and o.contact_id = person))
      and coalesce(o.sent_at, o.created_at) > coalesce(last_in, '-infinity'));
end
$function$;

CREATE OR REPLACE FUNCTION public.accept_my_invitations()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := auth.uid();
  my_email text;
  invitation public.org_invitations%rowtype;
  joined jsonb := '[]'::jsonb;
  company_name text;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  select lower(email) into my_email from auth.users where id = me and email_confirmed_at is not null;
  if my_email is null then
    return joined;
  end if;

  for invitation in
    select i.* from public.org_invitations i join public.organizations o on o.id = i.org_id
    where lower(i.email) = my_email and i.accepted_at is null and i.revoked_at is null
      and i.expires_at > now() and o.status = 'active'
    for update of i
  loop
    perform private.ensure_my_profile(case invitation.role when 'crew' then 'painter' else invitation.role end);
    -- An invitation also brings back someone who was deactivated, in the invited role.
    insert into public.org_members (org_id, user_id, role, is_active)
    values (invitation.org_id, me, invitation.role, true)
    on conflict (org_id, user_id) do update
      set role = case when public.org_members.role = 'owner' then 'owner' else excluded.role end,
          is_active = true, updated_at = now();
    update public.org_invitations set accepted_at = now(), accepted_by = me where id = invitation.id;
    select name into company_name from public.organizations where id = invitation.org_id;
    joined := joined || jsonb_build_object('org_id', invitation.org_id, 'name', company_name, 'role', invitation.role);
  end loop;
  return joined;
end
$function$;

CREATE OR REPLACE FUNCTION public.accept_public_change_order(requested_token text, requested_signer text, requested_selected text[] DEFAULT '{}'::text[], requested_signature text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.valid_signature_image(requested_signature) and not exists (
    select 1 from public.change_orders where public_token = requested_token and status = 'accepted') then
    raise exception 'Draw your signature to accept.' using errcode = '22023';
  end if;
  perform private.accept_change_order(requested_token, requested_signer, requested_selected);
  update public.change_orders set signature_image = requested_signature
  where public_token = requested_token and char_length(requested_token) >= 12
    and status = 'accepted' and signature_image is null
    and private.valid_signature_image(requested_signature);
end
$function$;

CREATE OR REPLACE FUNCTION public.accept_public_proposal(requested_token text, requested_signer text, requested_selected text[] DEFAULT '{}'::text[], requested_signature text DEFAULT NULL::text, requested_package text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.valid_signature_image(requested_signature) and not exists (
    select 1 from public.quotes where public_token = requested_token and status = 'accepted') then
    raise exception 'Draw your signature to accept.' using errcode = '22023';
  end if;
  perform private.accept_proposal(requested_token, requested_signer, requested_selected, requested_package);
  update public.quotes set signature_image = requested_signature
  where public_token = requested_token and char_length(requested_token) >= 12
    and status = 'accepted' and signature_image is null
    and private.valid_signature_image(requested_signature);
end
$function$;

CREATE OR REPLACE FUNCTION public.add_drip_template(requested_stage uuid, requested_template text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage public.pipeline_stages%rowtype;
  reviews jsonb;
  step_id uuid := gen_random_uuid();
begin
  select * into stage from public.pipeline_stages where id = requested_stage for update;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit drips.' using errcode = '42501';
  end if;
  if stage.pipeline <> 'jobs' or stage.record_status <> 'completed' then
    raise exception 'Templates go on a completed jobs stage.' using errcode = '22023';
  end if;
  if requested_template is null or requested_template not in ('review_request', 'aftercare') then
    raise exception 'Unknown template.' using errcode = '22023';
  end if;
  select coalesce(settings -> 'reviews', '{}'::jsonb) into reviews from public.organizations where id = stage.org_id;
  if requested_template = 'review_request' and nullif(reviews ->> 'link', '') is null then
    raise exception 'Add your review link in Settings first.' using errcode = '22023';
  end if;
  insert into public.drip_steps (id, org_id, stage_id, position, delay_minutes, channel, subject, body)
  values (
    step_id, stage.org_id, stage.id,
    coalesce((select max(position) from public.drip_steps where stage_id = stage.id), 0) + 1,
    1440 * case requested_template
      when 'review_request' then coalesce((reviews ->> 'request_delay_days')::integer, 3)
      else coalesce((reviews ->> 'aftercare_delay_days')::integer, 30) end,
    'email',
    case requested_template
      when 'review_request' then 'How did we do, {{first_name}}?'
      else 'Checking in on your project' end,
    case requested_template
      when 'review_request' then
        E'Hi {{first_name}},\n\nThank you for choosing {{company}}. We hope you love how everything turned out.\n\n'
        || E'If you have a minute, a quick review would mean a lot to our team:\n{{review_link}}\n\nThank you,\n{{company}}'
      else
        E'Hi {{first_name}},\n\nIt''s been a little while since we finished your project, and we wanted to check in. '
        || E'How is everything holding up?\n\nIf anything needs attention, reply to this email or call us at '
        || E'{{company_phone}} and we''ll take care of it.\n\nThanks again,\n{{company}}' end);
  return step_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.admin_entry_durations(started timestamp with time zone, ended timestamp with time zone, entry_status text, segments jsonb, on_site boolean, calculated_at timestamp with time zone)
 RETURNS TABLE(total_ms double precision, on_site_ms double precision, off_site_ms double precision)
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare clock_start timestamptz:=date_trunc('milliseconds',started); clock_end timestamptz:=date_trunc('milliseconds',case when entry_status='active' then calculated_at else coalesce(ended,calculated_at) end);
 raw jsonb; part jsonb; n integer; i integer; part_start timestamptz; part_end timestamptz; start_text text; end_text text; duration double precision; segmented double precision; last_mode text:=case when on_site=false then 'off_site' else 'on_site' end;
begin
 total_ms:=greatest(0,extract(epoch from(clock_end-clock_start))*1000);on_site_ms:=0;off_site_ms:=0;
 raw:=case when jsonb_typeof(segments)='array' and jsonb_array_length(segments)>0 then segments else jsonb_build_array(jsonb_build_object('mode',last_mode,'startedAt',started,'endedAt',coalesce(ended,calculated_at))) end;
 n:=jsonb_array_length(raw);
 for i in 0..n-1 loop
  part:=raw->i;start_text:=coalesce(part->>'startedAt',started::text);end_text:=case when entry_status='active' and i=n-1 and jsonb_typeof(segments)='array' and jsonb_array_length(segments)>0 then calculated_at::text else coalesce(part->>'endedAt',ended::text,calculated_at::text) end;
  if not pg_input_is_valid(start_text,'timestamptz') or not pg_input_is_valid(end_text,'timestamptz') then continue;end if;
  part_start:=date_trunc('milliseconds',start_text::timestamptz);part_end:=date_trunc('milliseconds',end_text::timestamptz);
  duration:=greatest(0,extract(epoch from(least(part_end,clock_end)-greatest(part_start,clock_start)))*1000);
  last_mode:=coalesce(part->>'mode',last_mode);
  if part->>'mode'='off_site' then off_site_ms:=off_site_ms+duration;else on_site_ms:=on_site_ms+duration;end if;
 end loop;
 segmented:=on_site_ms+off_site_ms;
 if segmented>total_ms and segmented>0 then on_site_ms:=on_site_ms*total_ms/segmented;off_site_ms:=off_site_ms*total_ms/segmented;
 elsif segmented<total_ms then if last_mode='off_site' then off_site_ms:=off_site_ms+total_ms-segmented;else on_site_ms:=on_site_ms+total_ms-segmented;end if;end if;
 return next;
end;$function$;

CREATE OR REPLACE FUNCTION public.agent_book_estimate(requested_org uuid, requested_lead uuid, requested_person uuid, requested_starts_at timestamp with time zone, requested_minutes integer DEFAULT 60)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  deal public.leads%rowtype := private.agent_lead(requested_org, requested_lead, true);
  zone text := coalesce((select timezone from public.organizations where id = requested_org), 'America/Toronto');
  ends timestamptz;
  person_name text;
  place text;
  appointment uuid := extensions.gen_random_uuid();
begin
  if requested_minutes is null or requested_minutes not between 15 and 480 then
    raise exception 'Appointments run 15 minutes to 8 hours.' using errcode = '22023';
  end if;
  if requested_starts_at is null or requested_starts_at < now() + interval '30 minutes' then
    raise exception 'Pick a time at least 30 minutes from now.' using errcode = '22023';
  end if;
  ends := requested_starts_at + make_interval(mins => requested_minutes);
  select coalesce(nullif(btrim(e.full_name), ''), e.email) into person_name
  from private.team_availability t
  join public.org_members m on m.org_id = t.org_id and m.user_id = t.user_id and m.is_active
  join public.employees e on e.id = t.user_id
  where t.org_id = requested_org and t.user_id = requested_person and t.takes_bookings;
  if person_name is null then
    raise exception 'That person does not take appointments. Use a person from find_times.' using errcode = '22023';
  end if;
  if exists (select 1 from public.appointments a
      where a.project_id = deal.id and a.status = 'scheduled' and a.ends_at > now()) then
    raise exception 'This lead already has an appointment booked.' using errcode = '22023';
  end if;
  -- Still free: no appointment of theirs (or nobody's) and nothing busy on their calendar.
  if exists (select 1 from public.appointments a
        where a.org_id = requested_org and a.status = 'scheduled'
          and (a.assigned_to = requested_person or a.assigned_to is null)
          and a.starts_at < ends and a.ends_at > requested_starts_at)
    or exists (select 1 from private.calendar_busy b
        join private.calendar_connections c on c.user_id = b.user_id and c.status = 'connected'
        where (b.user_id = requested_person or (c.org_id = requested_org and c.blocks_everyone))
          and b.starts_at < ends and b.ends_at > requested_starts_at) then
    raise exception 'That time is no longer free for %. Get fresh times with find_times.', person_name using errcode = '22023';
  end if;

  select coalesce(nullif(btrim(d.address), ''), deal.address) into place
  from (select 1) one left join public.project_directory d on d.id = deal.id;
  perform private.set_acting_org(requested_org);
  insert into public.appointments (id, org_id, project_id, title, starts_at, ends_at, assigned_to, location,
    notes, status, kind, created_by, message_rule_ids)
  values (appointment, requested_org, deal.id, 'On-Site Estimate', requested_starts_at, ends, requested_person,
    left(place, 500), 'Booked by the lead agent.', 'scheduled', 'estimate', null,
    coalesce((select array_agg(r.id order by r.id) from public.reminder_rules r
      where r.org_id = requested_org and r.target = 'appointment' and r.is_enabled and r.checked_by_default
        and (r.appointment_kind is null or r.appointment_kind = 'estimate')), '{}'::uuid[]));
  update public.leads l set
    status = case when l.status in ('new', 'contacted') then 'estimate_scheduled' else l.status end,
    estimate_appointment_on = (requested_starts_at at time zone zone)::date,
    updated_at = now()
  where l.id = deal.id;
  perform private.queue_schedule_messages('appointment', appointment, true, false);
  return jsonb_build_object('appointmentId', appointment, 'with', person_name,
    'startsAt', requested_starts_at, 'endsAt', ends,
    'when', to_char(requested_starts_at at time zone zone, 'FMDay, FMMonth FMDD "at" FMHH12:MI AM'),
    'address', place,
    'note', 'Booked. The customer gets the company''s usual confirmation and reminders.');
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_close_inquiry(requested_org uuid, requested_conversation uuid, requested_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype := private.agent_inquiry(requested_org, requested_conversation, false);
begin
  update public.conversations set agent_closed_at = coalesce(agent_closed_at, now()),
    agent_closed_reason = coalesce(nullif(left(btrim(requested_reason), 500), ''), 'No reason given'),
    is_unread = true
  where id = conversation.id;
  return jsonb_build_object('closed', true, 'note', 'Staff will see it in the Inbox. Do not text this number again.');
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_create_lead(requested_org uuid, requested_conversation uuid, requested_name text, requested_address text, requested_email text DEFAULT NULL::text, requested_request text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype := private.agent_inquiry(requested_org, requested_conversation, true);
  clean_name text := left(nullif(btrim(requested_name), ''), 160);
  clean_address text := left(nullif(btrim(requested_address), ''), 300);
  clean_email text := lower(nullif(btrim(requested_email), ''));
  digits text := regexp_replace(conversation.handle, '\D', '', 'g');
  customer uuid;
  existing uuid;
  deal uuid := extensions.gen_random_uuid();
  entry public.pipeline_stages%rowtype;
  called boolean;
  linked uuid;
begin
  if clean_name is null then
    raise exception 'Ask for their name first.' using errcode = '22023';
  end if;
  if clean_email is not null and clean_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    clean_email := null;
  end if;
  perform set_config('serviceflow.org_id', requested_org::text, true);
  select c.id into customer from public.contacts c
  where c.org_id = requested_org and c.kind = 'customer' and char_length(digits) >= 7
    and right(coalesce(nullif(c.normalized_phone, ''), regexp_replace(coalesce(c.phone, ''), '\D', '', 'g')), 10) = right(digits, 10)
  order by c.updated_at desc limit 1;
  if customer is null then
    customer := extensions.gen_random_uuid();
    insert into public.contacts (id, kind, name, email, phone, normalized_email, normalized_phone, metadata, org_id)
    values (customer, 'customer', clean_name, clean_email, conversation.handle, clean_email, digits,
      jsonb_build_object('source', 'lead_agent'), requested_org);
  else
    select l.id into existing from public.leads l
    where l.contact_id = customer and l.status in ('new', 'contacted', 'estimate_scheduled')
    order by l.created_at desc limit 1;
  end if;

  if existing is null then
    select exists (select 1 from public.conversation_messages m
      where m.conversation_id = conversation.id and m.direction = 'inbound' and m.channel = 'call') into called;
    select * into entry from public.pipeline_stages
    where org_id = requested_org and pipeline = 'sales' and not is_closed
    order by position limit 1;
    insert into public.leads (id, contact_id, status, source, address, created_at, captured_at, metadata, org_id)
    values (deal, customer, coalesce(entry.record_status, 'new'), case when called then 'Phone Call' else 'Text message' end,
      clean_address, now(), now(), jsonb_build_object('created_by', 'lead_agent'), requested_org);
    if entry.id is not null then
      insert into public.pipeline_placements (record_id, org_id, stage_id, moved_by)
      values (deal, requested_org, entry.id, null);
    end if;
    if nullif(btrim(requested_request), '') is not null then
      insert into public.project_notes (org_id, project_id, body, created_by)
      values (requested_org, deal, left(btrim(requested_request), 4000), null);
    end if;
  else
    deal := existing;
  end if;

  -- The calls and texts so far move onto the customer, like linking it in the Inbox.
  linked := private.conversation_for(requested_org, customer, conversation.handle);
  update public.conversation_messages set record_id = deal
  where conversation_id = linked and record_id is null;
  update public.outbound_messages set contact_id = customer, record_id = coalesce(record_id, deal), to_override = null
  where conversation_id = linked and contact_id is null;
  return jsonb_build_object('leadId', deal, 'existing', existing is not null,
    'note', case when existing is not null then 'This number already has an open lead; continue with it.'
      else 'Lead created. Use its leadId from now on (find_times, book_appointment, send_text).' end);
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_get_inquiry(requested_org uuid, requested_conversation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype := private.agent_inquiry(requested_org, requested_conversation, false);
begin
  return jsonb_build_object(
    'conversationId', conversation.id, 'phone', conversation.handle,
    'closed', conversation.agent_closed_at is not null, 'closedReason', conversation.agent_closed_reason,
    'companyTimezone', (select timezone from public.organizations where id = requested_org),
    'messages', coalesce((
      select jsonb_agg(jsonb_build_object('direction', m.direction, 'type', m.channel, 'text', m.text,
        'at', m.happened_at, 'fromAgent', m.from_agent) order by m.happened_at)
      from (
        select * from (
          select 'outbound' as direction, o.channel, o.body as text, coalesce(o.sent_at, o.scheduled_for) as happened_at,
            o.sent_by_agent as from_agent
          from public.outbound_messages o
          where o.conversation_id = conversation.id and o.status not in ('cancelled', 'skipped')
          union all
          select cm.direction, cm.channel, private.agent_message_text(cm.channel, cm.direction, cm.body, cm.call),
            cm.received_at, false
          from public.conversation_messages cm where cm.conversation_id = conversation.id
        ) everything
        order by happened_at desc
        limit 40) m), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_get_lead(requested_org uuid, requested_lead uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  deal public.leads%rowtype := private.agent_lead(requested_org, requested_lead, false);
  zone text := (select timezone from public.organizations where id = requested_org);
begin
  return (
    select jsonb_build_object(
      'leadId', deal.id, 'status', deal.status, 'name', c.name, 'phone', c.phone, 'email', c.email,
      'address', coalesce(nullif(btrim(d.address), ''), deal.address), 'source', deal.source,
      'createdAt', deal.created_at, 'companyTimezone', zone,
      'handedOff', deal.agent_handoff_at is not null, 'handoffReason', deal.agent_handoff_reason,
      'optedOutOfTexts', exists (select 1 from public.message_opt_outs o where o.contact_id = deal.contact_id and o.channel = 'sms'),
      'notes', coalesce((select jsonb_agg(n.body order by n.created_at) from public.project_notes n where n.project_id = deal.id), '[]'::jsonb),
      'messages', coalesce((
        select jsonb_agg(jsonb_build_object('direction', m.direction, 'channel', m.channel, 'body', m.body,
          'at', m.happened_at, 'status', m.status, 'fromAgent', m.from_agent) order by m.happened_at)
        from (
          select * from (
            select 'outbound' as direction, o.channel, o.body, coalesce(o.sent_at, o.scheduled_for) as happened_at,
              o.status, o.sent_by_agent as from_agent
            from public.outbound_messages o
            where o.org_id = requested_org and o.contact_id = deal.contact_id and o.status not in ('cancelled', 'skipped')
            union all
            select cm.direction, cm.channel, private.agent_message_text(cm.channel, cm.direction, cm.body, cm.call),
              cm.received_at, null, false
            from public.conversation_messages cm
            join public.conversations cv on cv.id = cm.conversation_id
            where cv.org_id = requested_org and cv.contact_id = deal.contact_id
          ) everything
          order by happened_at desc
          limit 40) m), '[]'::jsonb),
      'appointments', coalesce((
        select jsonb_agg(jsonb_build_object('title', a.title, 'startsAt', a.starts_at, 'endsAt', a.ends_at,
          'status', a.status, 'with', e.full_name) order by a.starts_at)
        from public.appointments a left join public.employees e on e.id = a.assigned_to
        where a.project_id = deal.id and a.status = 'scheduled'), '[]'::jsonb))
    from public.contacts c
    left join public.project_directory d on d.id = deal.id
    where c.id = deal.contact_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_hand_off(requested_org uuid, requested_lead uuid, requested_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  deal public.leads%rowtype := private.agent_lead(requested_org, requested_lead, false);
  reason text := coalesce(nullif(left(btrim(requested_reason), 500), ''), 'No reason given');
begin
  perform private.set_acting_org(requested_org);
  update public.leads set agent_handoff_at = coalesce(agent_handoff_at, now()), agent_handoff_reason = reason,
    updated_at = now()
  where id = deal.id;
  insert into public.project_notes (org_id, project_id, body, created_by)
  values (requested_org, deal.id, 'Lead agent handed this to a person: ' || reason, null);
  update public.conversations set is_unread = true
  where org_id = requested_org and contact_id = deal.contact_id;
  return jsonb_build_object('handedOff', true, 'note', 'Staff will take it from here. Do not message this lead again.');
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_key_org(requested_hash text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid;
begin
  update private.agent_keys set last_used_at = now()
  where key_hash = requested_hash and revoked_at is null
  returning org_id into company;
  return company;
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_new_inquiries(requested_org uuid, requested_since timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(x.inquiry order by x.latest desc), '[]'::jsonb)
  from (
    select reached.latest, jsonb_build_object(
      'conversationId', cv.id, 'phone', cv.handle, 'lastContactAt', reached.latest,
      'recent', coalesce((select jsonb_agg(jsonb_build_object('direction', r.direction, 'type', r.channel,
          'text', private.agent_message_text(r.channel, r.direction, r.body, r.call), 'at', r.received_at)
          order by r.received_at)
        from (select * from public.conversation_messages m where m.conversation_id = cv.id
          order by m.received_at desc limit 5) r), '[]'::jsonb),
      'textsSentByAgent', (select count(*) from public.outbound_messages o
        where o.conversation_id = cv.id and o.sent_by_agent and o.status <> 'cancelled')
    ) as inquiry
    from public.conversations cv
    cross join lateral (
      select max(m.received_at) as latest from public.conversation_messages m
      where m.conversation_id = cv.id and m.direction = 'inbound' and m.channel in ('sms', 'call')) reached
    where cv.org_id = requested_org and cv.contact_id is null and cv.agent_closed_at is null
      and cv.handle is not null and cv.handle not like '%@%'
      and reached.latest >= coalesce(requested_since, now() - interval '7 days')
    order by reached.latest desc
    limit 50) x
$function$;

CREATE OR REPLACE FUNCTION public.agent_new_leads(requested_org uuid, requested_since timestamp with time zone)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(x.lead order by x.created_at desc), '[]'::jsonb)
  from (
    select l.created_at, jsonb_build_object(
      'leadId', l.id, 'name', c.name, 'phone', c.phone, 'email', c.email,
      'address', coalesce(nullif(btrim(d.address), ''), l.address), 'source', l.source, 'createdAt', l.created_at,
      'request', (select n.body from public.project_notes n where n.project_id = l.id order by n.created_at limit 1),
      'textsSent', (select count(*) from public.outbound_messages m
        where m.org_id = l.org_id and m.contact_id = l.contact_id and m.channel = 'sms' and m.status <> 'cancelled'),
      'lastReplyAt', (select max(cm.received_at) from public.conversation_messages cm
        join public.conversations cv on cv.id = cm.conversation_id
        where cv.org_id = l.org_id and cv.contact_id = l.contact_id and cm.direction = 'inbound'),
      'optedOutOfTexts', exists (select 1 from public.message_opt_outs o where o.contact_id = l.contact_id and o.channel = 'sms')
    ) as lead
    from public.leads l
    join public.contacts c on c.id = l.contact_id
    left join public.project_directory d on d.id = l.id
    where l.org_id = requested_org
      and l.status in ('new', 'contacted')
      and l.agent_handoff_at is null
      and l.created_at >= coalesce(requested_since, now() - interval '7 days')
      and not exists (select 1 from public.appointments a where a.project_id = l.id and a.status = 'scheduled')
    order by l.created_at desc
    limit 50) x
$function$;

CREATE OR REPLACE FUNCTION public.agent_send_text(requested_org uuid, requested_lead uuid, requested_body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  deal public.leads%rowtype := private.agent_lead(requested_org, requested_lead, true);
  zone text := coalesce((select timezone from public.organizations where id = requested_org), 'America/Toronto');
  local_hour integer := extract(hour from now() at time zone zone);
  phone text;
  last_reply timestamptz;
  last_reply_body text;
  waiting integer;
  conversation uuid;
  message_id uuid := extensions.gen_random_uuid();
begin
  if nullif(btrim(requested_body), '') is null or char_length(requested_body) > 1000 then
    raise exception 'Write a text of up to 1000 characters.' using errcode = '22023';
  end if;
  select nullif(btrim(c.phone), '') into phone from public.contacts c where c.id = deal.contact_id;
  if phone is null then
    raise exception 'This lead has no phone number; hand it to a person.' using errcode = '22023';
  end if;
  if exists (select 1 from public.message_opt_outs o where o.contact_id = deal.contact_id and o.channel = 'sms') then
    raise exception 'This customer opted out of texts. Do not text them.' using errcode = '42501';
  end if;
  -- Any call or text back counts as a reply; STOP is read from their last text.
  select max(cm.received_at) into last_reply
  from public.conversation_messages cm
  join public.conversations cv on cv.id = cm.conversation_id
  where cv.org_id = requested_org and cv.contact_id = deal.contact_id and cm.direction = 'inbound';
  select cm.body into last_reply_body
  from public.conversation_messages cm
  join public.conversations cv on cv.id = cm.conversation_id
  where cv.org_id = requested_org and cv.contact_id = deal.contact_id
    and cm.direction = 'inbound' and cm.channel = 'sms'
  order by cm.received_at desc limit 1;
  if last_reply_body ~* '^\s*(stop|stopall|unsubscribe|cancel|end|quit)\s*[.!]*\s*$' then
    insert into public.message_opt_outs (contact_id, channel, org_id)
    values (deal.contact_id, 'sms', requested_org) on conflict do nothing;
    raise exception 'The customer replied STOP. They are now opted out; do not text them.' using errcode = '42501';
  end if;
  if not exists (select 1 from private.org_messaging
      where org_id = requested_org and quo_api_key is not null and quo_from_number is not null) then
    raise exception 'Texting is not set up (Quo is not connected).' using errcode = '22023';
  end if;
  if (local_hour < 8 or local_hour >= 20) then
    raise exception 'Texts only go out from 8 AM to 8 PM company time (it is now % there). Try again later.',
      to_char(now() at time zone zone, 'FMHH12:MI AM') using errcode = '22023';
  end if;
  select count(*) into waiting
  from public.outbound_messages o
  where o.org_id = requested_org and o.contact_id = deal.contact_id and o.channel = 'sms'
    and o.sent_by_agent and o.status <> 'cancelled'
    and o.created_at > coalesce(last_reply, '-infinity');
  if waiting >= 3 then
    raise exception 'Three texts are already waiting for a reply. Wait for the customer, or hand the lead to a person.'
      using errcode = '22023';
  end if;

  perform private.set_acting_org(requested_org);
  conversation := private.conversation_for(requested_org, deal.contact_id, null);
  insert into public.outbound_messages (id, org_id, record_id, contact_id, conversation_id, channel, body, created_by, sent_by_agent)
  values (message_id, requested_org, deal.id, deal.contact_id, conversation, 'sms', btrim(requested_body), null, true);
  if conversation is not null then
    perform private.touch_conversation(conversation, 'sms', 'outbound',
      private.message_preview(requested_body, null, false), now(), false);
  end if;
  update public.leads set status = 'contacted', updated_at = now() where id = deal.id and status = 'new';
  return jsonb_build_object('messageId', message_id, 'status', 'queued',
    'note', 'Sends within a minute from the company''s number.');
end
$function$;

CREATE OR REPLACE FUNCTION public.agent_text_inquiry(requested_org uuid, requested_conversation uuid, requested_body text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype := private.agent_inquiry(requested_org, requested_conversation, true);
  zone text := coalesce((select timezone from public.organizations where id = requested_org), 'America/Toronto');
  local_hour integer := extract(hour from now() at time zone zone);
  last_in timestamptz;
  last_text text;
  waiting integer;
  message_id uuid := extensions.gen_random_uuid();
begin
  if nullif(btrim(requested_body), '') is null or char_length(requested_body) > 1000 then
    raise exception 'Write a text of up to 1000 characters.' using errcode = '22023';
  end if;
  select cm.body into last_text from public.conversation_messages cm
  where cm.conversation_id = conversation.id and cm.direction = 'inbound' and cm.channel = 'sms'
  order by cm.received_at desc limit 1;
  if last_text ~* '^\s*(stop|stopall|unsubscribe|cancel|end|quit)\s*[.!]*\s*$' then
    update public.conversations set agent_closed_at = now(), agent_closed_reason = 'Replied STOP'
    where id = conversation.id;
    raise exception 'They replied STOP. The conversation is closed; do not text them.' using errcode = '42501';
  end if;
  if not exists (select 1 from private.org_messaging
      where org_id = requested_org and quo_api_key is not null and quo_from_number is not null) then
    raise exception 'Texting is not set up (Quo is not connected).' using errcode = '22023';
  end if;
  if (local_hour < 8 or local_hour >= 20) then
    raise exception 'Texts only go out from 8 AM to 8 PM company time (it is now % there). Try again later.',
      to_char(now() at time zone zone, 'FMHH12:MI AM') using errcode = '22023';
  end if;
  select max(cm.received_at) into last_in from public.conversation_messages cm
  where cm.conversation_id = conversation.id and cm.direction = 'inbound';
  select count(*) into waiting from public.outbound_messages o
  where o.conversation_id = conversation.id and o.sent_by_agent and o.status <> 'cancelled'
    and o.created_at > coalesce(last_in, '-infinity');
  if waiting >= 3 then
    raise exception 'Three texts are already waiting for a reply. Wait, or hand it to a person.' using errcode = '22023';
  end if;

  perform private.set_acting_org(requested_org);
  insert into public.outbound_messages (id, org_id, contact_id, conversation_id, channel, body, to_override,
    created_by, sent_by_agent)
  values (message_id, requested_org, null, conversation.id, 'sms', btrim(requested_body), conversation.handle,
    null, true);
  perform private.touch_conversation(conversation.id, 'sms', 'outbound',
    private.message_preview(requested_body, null, false), now(), false);
  return jsonb_build_object('messageId', message_id, 'status', 'queued',
    'note', 'Sends within a minute from the company''s number.');
end
$function$;

CREATE OR REPLACE FUNCTION public.apply_task_template(requested_job_id uuid, requested_template_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  chosen public.task_templates%rowtype;
  job_org uuid;
  next_order integer;
  item jsonb;
  added integer := 0;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select * into chosen from public.task_templates where id = requested_template_id;
  if not found then raise exception 'Template not found'; end if;
  select org_id into job_org from public.jobs where id = requested_job_id;
  if not found then raise exception 'Job not found'; end if;
  if chosen.org_id <> job_org then
    raise exception 'Templates only apply to jobs in their company.' using errcode = '42501';
  end if;

  select coalesce(max(task.sort_order), 0) into next_order
  from public.job_tasks task
  where task.job_id = requested_job_id;

  for item in
    select entry.value from jsonb_array_elements(chosen.items) with ordinality as entry(value, position)
    order by entry.position
  loop
    next_order := next_order + 1;
    perform public.save_job_task(
      requested_job_id, null, item->>'title', nullif(btrim(item->>'notes'), ''), null, next_order);
    added := added + 1;
  end loop;
  return added;
end
$function$;

CREATE OR REPLACE FUNCTION public.booking_context(requested_org uuid, requested_from timestamp with time zone, requested_to timestamp with time zone, requested_user uuid DEFAULT NULL::uuid, requested_exclude uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s private.booking_settings%rowtype;
  people uuid[];
begin
  select * into s from private.booking_settings where org_id = requested_org;
  select array_agg(a.user_id) into people
  from private.team_availability a
  join public.org_members m on m.org_id = a.org_id and m.user_id = a.user_id and m.is_active
  where a.org_id = requested_org and a.takes_bookings and (requested_user is null or a.user_id = requested_user);

  return jsonb_build_object(
    'timezone', (select timezone from public.organizations where id = requested_org),
    'bufferMinutes', coalesce(s.buffer_minutes, 0),
    'travelMinutes', coalesce(s.travel_minutes, 30),
    'people', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.user_id, 'name', coalesce(nullif(btrim(e.full_name), ''), e.email, 'Team member'),
        'hours', a.hours, 'maxPerDay', a.max_per_day))
      from private.team_availability a
      join public.employees e on e.id = a.user_id
      where a.org_id = requested_org and a.user_id = any(people)), '[]'::jsonb),
    -- ServiceFlow appointments, and timed events on each person's calendar and
    -- on calendars that block everyone (such as DripJobs bookings): those are
    -- visits too, so times land next to them with the drive in between.
    'appointments', coalesce((
      select jsonb_agg(v.visit)
      from (
        select jsonb_build_object(
          'userId', a.assigned_to, 'startsAt', a.starts_at, 'endsAt', a.ends_at,
          'title', coalesce(nullif(btrim(d.name), ''), nullif(btrim(a.title), '')),
          'location', coalesce(nullif(btrim(a.location), ''), nullif(btrim(d.address), ''))) as visit
        from public.appointments a
        left join public.project_directory d on d.id = a.project_id
        where a.org_id = requested_org and a.status = 'scheduled'
          and (a.assigned_to = any(people) or a.assigned_to is null)
          and a.starts_at < requested_to and a.ends_at > requested_from
          and a.id is distinct from requested_exclude
        union all
        select jsonb_build_object(
          'userId', x.person, 'startsAt', x.starts_at, 'endsAt', x.ends_at, 'title', x.title, 'location', x.location)
        from (
          select b.user_id as person, b.starts_at, b.ends_at, nullif(btrim(b.title), '') as title, b.location
          from private.calendar_busy b
          join private.calendar_connections c on c.user_id = b.user_id and c.status = 'connected'
          where b.user_id = any(people) and not b.all_day
            and b.starts_at < requested_to and b.ends_at > requested_from
          union
          select p.person, b.starts_at, b.ends_at, nullif(btrim(b.title), ''), b.location
          from private.calendar_busy b
          join private.calendar_connections c
            on c.user_id = b.user_id and c.status = 'connected' and c.org_id = requested_org and c.blocks_everyone
          cross join unnest(people) as p(person)
          where not b.all_day and b.starts_at < requested_to and b.ends_at > requested_from) x) v), '[]'::jsonb),
    -- Each person's own calendar, and calendars that block everyone.
    'busy', coalesce((
      select jsonb_agg(jsonb_build_object('userId', x.person, 'startsAt', x.starts_at, 'endsAt', x.ends_at))
      from (
        select b.user_id as person, b.starts_at, b.ends_at
        from private.calendar_busy b
        join private.calendar_connections c on c.user_id = b.user_id and c.status = 'connected'
        where b.user_id = any(people) and b.starts_at < requested_to and b.ends_at > requested_from
        union
        select p.person, b.starts_at, b.ends_at
        from private.calendar_busy b
        join private.calendar_connections c
          on c.user_id = b.user_id and c.status = 'connected' and c.org_id = requested_org and c.blocks_everyone
        cross join unnest(people) as p(person)
        where b.starts_at < requested_to and b.ends_at > requested_from) x), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.booking_staff_org()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can book appointments.' using errcode = '42501';
  end if;
  return company;
end
$function$;

CREATE OR REPLACE FUNCTION public.bulk_add_label(requested_records uuid[], requested_contacts uuid[], requested_label uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.require_bulk_manager(requested_records, requested_contacts);
  covered integer;
begin
  if not exists (select 1 from public.project_labels where id = requested_label and org_id = company) then
    raise exception 'Label not found.' using errcode = 'P0002';
  end if;
  insert into public.project_workspace (project_id, job_id, lead_id, org_id)
  select t.id, t.job_id, t.lead_id, company
  from private.bulk_targets(company, requested_records, requested_contacts) t
  on conflict (project_id) do nothing;
  -- Trashed deals and jobs keep their labels as they are.
  insert into public.project_label_links (project_id, label_id, org_id)
  select t.id, requested_label, company
  from private.bulk_targets(company, requested_records, requested_contacts) t
  join public.project_workspace w on w.project_id = t.id and w.trashed_at is null
  on conflict do nothing;
  select count(*) into covered
  from private.bulk_targets(company, requested_records, requested_contacts) t
  join public.project_workspace w on w.project_id = t.id and w.trashed_at is null;
  return covered;
end
$function$;

CREATE OR REPLACE FUNCTION public.bulk_assign_salesperson(requested_records uuid[], requested_contacts uuid[], requested_salesperson uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.require_bulk_manager(requested_records, requested_contacts);
  covered integer;
begin
  if requested_salesperson is not null and not exists (
    select 1 from public.org_members
    where org_id = company and user_id = requested_salesperson and is_active) then
    raise exception 'Choose someone on your team.' using errcode = '22023';
  end if;
  with targets as (
    select t.id from private.bulk_targets(company, requested_records, requested_contacts) t
  ), written as (
    insert into public.deal_settings as d (record_id, org_id, salesperson_id)
    select t.id, company, requested_salesperson from targets t
    on conflict (record_id) do update set salesperson_id = excluded.salesperson_id, updated_at = now()
    where d.salesperson_id is distinct from excluded.salesperson_id
    returning 1
  )
  select count(*) into covered from targets;
  return covered;
end
$function$;

CREATE OR REPLACE FUNCTION public.cached_travel_times(requested_pairs jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
    'from', t.from_key, 'to', t.to_key, 'seconds', t.seconds, 'meters', t.meters)), '[]'::jsonb)
  from jsonb_to_recordset(coalesce(requested_pairs, '[]'::jsonb)) p(from_key text, to_key text)
  join private.travel_times t on t.from_key = p.from_key and t.to_key = p.to_key
  where t.fetched_at > now() - interval '60 days'
$function$;

CREATE OR REPLACE FUNCTION public.claim_calendar_busy(batch_size integer DEFAULT 10)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result jsonb;
begin
  with due as (
    select c.user_id from private.calendar_connections c
    where c.status = 'connected'
      and (c.busy_synced_at is null or c.busy_synced_at < now() - interval '10 minutes')
      and (c.blocks_everyone or exists (select 1 from private.team_availability a
        where a.org_id = c.org_id and a.user_id = c.user_id and a.takes_bookings))
    order by c.busy_synced_at nulls first
    limit greatest(1, least(batch_size, 50))
    for update of c skip locked
  ), claimed as (
    update private.calendar_connections c set busy_synced_at = now()
    from due where c.user_id = due.user_id
    returning c.*
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'userId', c.user_id, 'refreshToken', c.refresh_token, 'calendarId', c.calendar_id,
    'timezone', o.timezone, 'since', now() - interval '35 days', 'until', now() + interval '62 days')), '[]'::jsonb)
  into result
  from claimed c
  join public.organizations o on o.id = c.org_id;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION public.claim_calendar_sync(batch_size integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result jsonb;
begin
  with due as (
    select q.user_id, q.source_kind, q.source_id from private.calendar_sync_queue q
    where q.lease_until is null or q.lease_until < now()
    order by q.queued_at
    limit greatest(1, least(batch_size, 200))
    for update skip locked
  ), claimed as (
    update private.calendar_sync_queue q set lease_until = now() + interval '5 minutes', attempts = q.attempts + 1
    from due
    where q.user_id = due.user_id and q.source_kind = due.source_kind and q.source_id = due.source_id
    returning q.*
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'userId', q.user_id, 'sourceKind', q.source_kind, 'sourceId', q.source_id, 'attempts', q.attempts,
      'refreshToken', c.refresh_token, 'calendarId', coalesce(l.calendar_id, c.calendar_id),
      'existingEventId', l.google_event_id,
      'event', case
        when c.status = 'disconnecting' then null
        when q.source_kind = 'appointment' then (
          select jsonb_build_object(
            'summary', a.title || coalesce(' — ' || d.name, '')
              || case when a.assigned_to is distinct from q.user_id
                then coalesce(' (' || nullif(btrim(e.full_name), '') || ')', '') else '' end,
            'location', coalesce(a.location, d.address),
            'description', a.notes, 'projectId', a.project_id,
            'start', jsonb_build_object('dateTime', a.starts_at),
            'end', jsonb_build_object('dateTime', a.ends_at))
          from public.appointments a
          left join public.project_directory d on d.id = a.project_id
          left join public.employees e on e.id = a.assigned_to
          where a.id = q.source_id and c.sync_appointments
            and private.sees_appointment(q.user_id, a.org_id, a.assigned_to)
            and a.status <> 'cancelled')
        else (
          select jsonb_build_object(
            'summary', j.name,
            'location', coalesce(j.formatted_address, j.address_line_1),
            'description', (select 'Crew: ' || cr.name from public.job_crews jc
              join public.crews cr on cr.id = jc.crew_id where jc.job_id = j.id),
            'projectId', j.id,
            'start', case when j.scheduled_start_time is null
              then jsonb_build_object('date', j.scheduled_on)
              else jsonb_build_object(
                'dateTime', (j.scheduled_on + j.scheduled_start_time) at time zone o.timezone,
                'timeZone', o.timezone) end,
            'end', case when j.scheduled_start_time is null
              then jsonb_build_object('date', coalesce(j.scheduled_end_on, j.scheduled_on) + 1)
              else jsonb_build_object(
                'dateTime', (coalesce(j.scheduled_end_on, j.scheduled_on) + j.scheduled_end_time) at time zone o.timezone,
                'timeZone', o.timezone) end)
          from public.jobs j
          join public.organizations o on o.id = j.org_id
          where j.id = q.source_id and c.sync_jobs and j.scheduled_on is not null
            and j.archived_at is null and j.is_feed_visible is not false
            and j.status in ('scheduled', 'active', 'completed'))
      end)), '[]'::jsonb)
  into result
  from claimed q
  join private.calendar_connections c on c.user_id = q.user_id
  left join private.calendar_event_links l
    on l.user_id = q.user_id and l.source_kind = q.source_kind and l.source_id = q.source_id;
  -- Items whose connection is gone have nothing to do.
  delete from private.calendar_sync_queue q
  where not exists (select 1 from private.calendar_connections c where c.user_id = q.user_id);
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION public.claim_outbound_messages(batch_size integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  result jsonb;
begin
  update public.outbound_messages m set status = 'skipped', error = r.reason
  from (
    select q.id, coalesce(private.opt_out_reason(q), case
      when nullif(btrim(coalesce(q.to_override, case q.channel when 'email' then c.email else c.phone end)), '') is null
        then case q.channel when 'email' then 'Customer has no email address.' else 'Customer has no mobile number.' end
      end) as reason
    from public.outbound_messages q
    left join public.contacts c on c.id = q.contact_id
    where q.status = 'queued' and q.scheduled_for <= now()
  ) r
  where m.id = r.id and r.reason is not null;

  with due as (
    select id from public.outbound_messages
    where (status = 'queued' and scheduled_for <= now())
      or (status = 'sending' and lease_until < now())
    order by scheduled_for
    limit greatest(1, least(batch_size, 200))
    for update skip locked
  ), claimed as (
    update public.outbound_messages m set status = 'sending', lease_until = now() + interval '5 minutes'
    from due where m.id = due.id
    returning m.*
  )
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', m.id, 'channel', m.channel, 'kind', private.message_kind(m::public.outbound_messages),
      'to', btrim(coalesce(m.to_override, case when m.channel = 'email' then c.email else c.phone end)),
      'subject', private.fill_placeholders(m.subject, c.name, o.name, o.phone),
      'body', private.fill_placeholders(m.body, c.name, o.name, o.phone),
      'attachments', m.attachments,
      'proposalToken', (
        select q.public_token from public.quotes q
        where q.lead_id = coalesce(
            (select id from public.leads where id = m.record_id),
            (select lead_id from public.jobs where id = m.record_id))
          and q.status in ('sent', 'accepted') and q.public_token is not null
        order by q.sent_at desc nulls last limit 1),
      'documentPath', case m.document_kind
        when 'proposal' then (select '/p/' || public_token from public.quotes where id = m.document_id)
        when 'change_order' then (select '/co/' || public_token from public.change_orders where id = m.document_id)
        when 'invoice' then (select '/i/' || public_token from public.invoices where id = m.document_id)
      end,
      -- An email reply threads under the customer's latest email.
      'inReplyTo', case when m.channel = 'email' and m.conversation_id is not null then (
        select cm.provider_message_id from public.conversation_messages cm
        where cm.conversation_id = m.conversation_id and cm.channel = 'email' and cm.direction = 'inbound'
          and cm.provider_message_id like '<%>'
        order by cm.received_at desc limit 1) end,
      'companyName', o.name,
      'replyTo', s.reply_to_email,
      'quoApiKey', s.quo_api_key,
      'quoFrom', s.quo_from_number)), '[]'::jsonb)
  into result
  from claimed m
  left join public.contacts c on c.id = m.contact_id
  join public.organizations o on o.id = m.org_id
  left join private.org_messaging s on s.org_id = m.org_id;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION public.claim_quo_sync(requested_org uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  claimed private.org_messaging%rowtype;
begin
  update private.org_messaging s set quo_sync_lease_until = now() + interval '3 minutes'
  where s.org_id = (
    select org_id from private.org_messaging
    where quo_sync_status = 'running' and quo_api_key is not null and quo_phone_number_id is not null
      and (quo_sync_lease_until is null or quo_sync_lease_until < now())
      and (requested_org is null or org_id = requested_org)
    order by quo_sync_started_at
    limit 1
    for update skip locked)
  returning * into claimed;
  if not found then
    return null;
  end if;
  return jsonb_build_object(
    'orgId', claimed.org_id,
    'apiKey', claimed.quo_api_key,
    'phoneNumberId', claimed.quo_phone_number_id,
    'number', claimed.quo_from_number,
    'cursor', claimed.quo_sync_cursor,
    'since', claimed.quo_sync_since);
end
$function$;

CREATE OR REPLACE FUNCTION public.clear_quo_connection(requested_org uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update private.org_messaging set
    quo_api_key = null, quo_phone_number_id = null, quo_from_number = null, quo_line_name = null,
    quo_webhook_id = null, quo_webhook_secret = null, quo_call_webhook_id = null, quo_call_webhook_secret = null,
    quo_sync_status = null, quo_sync_cursor = null, quo_sync_since = null, quo_sync_started_at = null,
    quo_sync_finished_at = null, quo_sync_error = null, quo_sync_lease_until = null, quo_synced_conversations = 0,
    updated_at = now()
  where org_id = requested_org
$function$;

CREATE OR REPLACE FUNCTION public.complete_calendar_sync(requested_user uuid, requested_kind text, requested_source uuid, requested_event_id text, requested_calendar_id text, requested_error text DEFAULT NULL::text, requested_connection_error boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if requested_error is not null then
    update private.calendar_sync_queue set last_error = left(requested_error, 1000),
      lease_until = now() + least(interval '1 hour', interval '2 minutes' * attempts * attempts)
    where user_id = requested_user and source_kind = requested_kind and source_id = requested_source;
    update private.calendar_connections
    set last_error = left(requested_error, 1000),
      status = case when requested_connection_error and status = 'connected' then 'error' else status end,
      updated_at = now()
    where user_id = requested_user;
    return;
  end if;
  if requested_event_id is null then
    delete from private.calendar_event_links
    where user_id = requested_user and source_kind = requested_kind and source_id = requested_source;
  else
    insert into private.calendar_event_links (user_id, source_kind, source_id, google_event_id, calendar_id)
    values (requested_user, requested_kind, requested_source, requested_event_id, requested_calendar_id)
    on conflict (user_id, source_kind, source_id) do update
      set google_event_id = excluded.google_event_id, calendar_id = excluded.calendar_id, updated_at = now();
  end if;
  delete from private.calendar_sync_queue
  where user_id = requested_user and source_kind = requested_kind and source_id = requested_source;
  update private.calendar_connections set status = 'connected', last_error = null, updated_at = now()
  where user_id = requested_user and (status = 'error' or last_error is not null);
  delete from private.calendar_connections c
  where c.user_id = requested_user and c.status = 'disconnecting'
    and not exists (select 1 from private.calendar_event_links l where l.user_id = c.user_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.complete_outbound_message(requested_id uuid, requested_status text, requested_error text DEFAULT NULL::text, requested_provider_id text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  done public.outbound_messages%rowtype;
  conversation uuid;
begin
  update public.outbound_messages set
    status = requested_status,
    error = left(requested_error, 1000),
    provider_message_id = requested_provider_id,
    sent_at = case when requested_status = 'sent' then now() else sent_at end,
    lease_until = null
  where id = requested_id and status = 'sending'
    and requested_status in ('sent', 'failed', 'skipped')
  returning * into done;
  if not found or requested_status <> 'sent' then
    return;
  end if;
  select v.id into conversation from public.conversations v
  where v.last_message_at is not null and (v.id = done.conversation_id
    or (done.to_override is null and v.org_id = done.org_id and v.contact_id = done.contact_id))
  order by (v.id = done.conversation_id) desc
  limit 1;
  if conversation is not null then
    perform private.touch_conversation(conversation, done.channel, 'outbound',
      private.message_preview(
        private.fill_placeholders(done.body, c.name, o.name, o.phone), done.subject,
        jsonb_array_length(done.attachments) > 0), now(), null)
    from public.organizations o
    left join public.contacts c on c.id = done.contact_id
    where o.id = done.org_id;
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.convert_lead_to_job(requested_lead_id uuid, requested_quote_id uuid, requested_name text DEFAULT NULL::text, requested_scheduled_on date DEFAULT NULL::date)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org((select org_id from public.leads where id = requested_lead_id));
  return private.convert_lead_to_job__unscoped(
    requested_lead_id, requested_quote_id, requested_name, requested_scheduled_on);
end
$function$;

CREATE OR REPLACE FUNCTION public.create_agent_key(requested_name text DEFAULT 'Lead agent'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
  secret text := 'sfa_' || encode(extensions.gen_random_bytes(24), 'hex');
  new_id uuid := extensions.gen_random_uuid();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can create agent keys.' using errcode = '42501';
  end if;
  insert into private.agent_keys (id, org_id, name, key_hash, key_prefix, created_by)
  values (new_id, company, coalesce(nullif(left(btrim(requested_name), 80), ''), 'Lead agent'),
    encode(extensions.digest(secret, 'sha256'), 'hex'), left(secret, 12), auth.uid());
  return jsonb_build_object('id', new_id, 'key', secret);
end
$function$;

CREATE OR REPLACE FUNCTION public.create_company(requested_name text, requested_trade text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  me uuid := auth.uid();
  clean_name text := btrim(coalesce(requested_name, ''));
  base_slug text;
  new_org public.organizations%rowtype;
begin
  if me is null then
    raise exception 'Sign in first.' using errcode = '42501';
  end if;
  if clean_name = '' or length(clean_name) > 120 then
    raise exception 'Enter a company name (up to 120 characters).' using errcode = '22023';
  end if;
  if requested_trade is not null and requested_trade not in (
    'painting', 'plumbing', 'electrical', 'hvac', 'cleaning', 'landscaping',
    'general_contracting', 'other') then
    raise exception 'Choose a trade from the list.' using errcode = '22023';
  end if;
  if (select count(*) from public.organizations where created_by = me) >= 3 then
    raise exception 'You can create up to 3 companies. Contact support for more.' using errcode = '22023';
  end if;

  base_slug := coalesce(
    nullif(trim(both '-' from regexp_replace(lower(clean_name), '[^a-z0-9]+', '-', 'g')), ''),
    'company');
  insert into public.organizations (name, slug, trade, created_by)
  values (clean_name, left(base_slug, 60) || '-' || substr(md5(extensions.gen_random_uuid()::text), 1, 6),
          requested_trade, me)
  returning * into new_org;

  -- Owners get the legacy admin role so older app versions show manager screens.
  perform private.ensure_my_profile('admin');
  insert into public.org_members (org_id, user_id, role, is_active)
  values (new_org.id, me, 'owner', true);

  return jsonb_build_object('org_id', new_org.id, 'name', new_org.name, 'role', 'owner');
end
$function$;

CREATE OR REPLACE FUNCTION public.create_customer_contact(request_id uuid, contact_name text, contact_email text DEFAULT NULL::text, contact_phone text DEFAULT NULL::text, contact_address text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(private.web_org_id());
  return private.create_customer_contact__unscoped(
    request_id, contact_name, contact_email, contact_phone, contact_address);
end
$function$;

CREATE OR REPLACE FUNCTION public.create_lead(requested_id uuid, requested_contact uuid, requested_address text DEFAULT ''::text, requested_source text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target_org uuid := (select org_id from public.contacts where id = requested_contact);
begin
  if target_org is null then
    raise exception 'Choose a customer.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(target_org) then
    raise exception 'Only managers can add deals.' using errcode = '42501';
  end if;
  if requested_id is null or length(requested_address) > 500 or length(requested_source) > 120 then
    raise exception 'Enter a shorter address or source.' using errcode = '22023';
  end if;
  perform private.set_acting_org(target_org);
  if exists (select 1 from public.leads where id = requested_id) then
    if not exists (select 1 from public.leads where id = requested_id
      and contact_id = requested_contact and metadata ->> 'created_by' = auth.uid()::text) then
      raise exception 'Deal ID already exists.' using errcode = '23505';
    end if;
    return requested_id;
  end if;
  insert into public.leads (id, contact_id, status, source, address, created_at, captured_at, metadata)
  values (requested_id, requested_contact, 'new', nullif(btrim(requested_source), ''),
    nullif(btrim(requested_address), ''), now(), now(),
    jsonb_build_object('created_by', auth.uid()));
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.create_workspace_project(requested_id uuid, requested_name text, requested_contact uuid, requested_address text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE sql
 SET search_path TO ''
AS $function$ select private.create_workspace_project(requested_id,requested_name,requested_contact,requested_address); $function$;

CREATE OR REPLACE FUNCTION public.decline_public_change_order(requested_token text, requested_reason text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_order public.change_orders%rowtype;
begin
  select * into found_order from public.change_orders
  where public_token = requested_token and char_length(requested_token) >= 12
  for update;
  if not found then
    raise exception 'Change order not found.' using errcode = 'P0002';
  end if;
  if found_order.status = 'declined' then
    return;
  end if;
  if found_order.status <> 'sent' then
    raise exception 'This change order is no longer open.' using errcode = '22023';
  end if;
  update public.change_orders set status = 'declined', declined_at = now(),
    decline_reason = left(nullif(btrim(requested_reason), ''), 2000), updated_at = now()
  where id = found_order.id;
end
$function$;

CREATE OR REPLACE FUNCTION public.decline_public_proposal(requested_token text, requested_reason text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_quote public.quotes%rowtype;
begin
  select * into found_quote from public.quotes
  where public_token = requested_token and char_length(requested_token) >= 12
  for update;
  if not found then
    raise exception 'Proposal not found.' using errcode = 'P0002';
  end if;
  if found_quote.status = 'declined' then
    return;
  end if;
  if found_quote.status <> 'sent' then
    raise exception 'This proposal is no longer open.' using errcode = '22023';
  end if;
  perform set_config('serviceflow.org_id', found_quote.org_id::text, true);
  update public.quotes set status = 'declined', declined_at = now(),
    decline_reason = left(nullif(btrim(requested_reason), ''), 2000), updated_at = now()
  where id = found_quote.id;
  update public.leads set status = 'lost', updated_at = now()
  where id = found_quote.lead_id and status in ('estimated', 'proposal_sent');
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_catalog_item(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_org_manager((select org_id from public.catalog_items where id = requested_id)) then
    raise exception 'Only managers can edit the catalog.' using errcode = '42501';
  end if;
  delete from public.catalog_items where id = requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_crew(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can manage crews.' using errcode = '42501';
  end if;
  delete from public.crews where id = requested_id and org_id = company;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_drip_step(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_org_manager((select org_id from public.drip_steps where id = requested_id)) then
    raise exception 'Only managers can edit drips.' using errcode = '42501';
  end if;
  update public.outbound_messages set status = 'cancelled', error = 'Drip step deleted.'
  where drip_step_id = requested_id and status = 'queued';
  delete from public.drip_steps where id = requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_invoice_payment(requested_payment uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  invoice uuid := (select invoice_id from public.invoice_payments where id = requested_payment);
begin
  if invoice is null then
    return;
  end if;
  perform private.invoice_for_manager(invoice);
  delete from public.invoice_payments where id = requested_payment;
  update public.invoices set updated_at = now() where id = invoice;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_pipeline_stage(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage public.pipeline_stages%rowtype;
begin
  select * into stage from public.pipeline_stages where id = requested_id for update;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit the pipeline.' using errcode = '42501';
  end if;
  if exists (select 1 from public.pipeline_placements where stage_id = stage.id) then
    raise exception 'Move the cards out of "%" first.', stage.name using errcode = '22023';
  end if;
  if not exists (select 1 from public.pipeline_stages where org_id = stage.org_id and pipeline = stage.pipeline
      and record_status = stage.record_status and id <> stage.id) then
    raise exception '"%" is the last column for its status; add another before deleting it.', stage.name using errcode = '22023';
  end if;
  delete from public.pipeline_stages where id = stage.id;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_pipeline_view(requested_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  delete from public.pipeline_views
  where id = requested_id and user_id = auth.uid() and org_id = private.home_org_id()
$function$;

CREATE OR REPLACE FUNCTION public.delete_project_note(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.require_project_manager((select project_id from public.project_notes where id = requested_id));
  delete from public.project_notes where id = requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_proposal(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.quotes%rowtype;
begin
  select * into existing from public.quotes where id = requested_id for update;
  if not found then
    return;
  end if;
  if not private.is_org_manager(existing.org_id) then
    raise exception 'Only managers can delete proposals.' using errcode = '42501';
  end if;
  if existing.status <> 'draft' then
    raise exception 'Only unsent proposals can be deleted.' using errcode = '22023';
  end if;
  perform private.set_acting_org(existing.org_id);
  delete from public.quotes where id = requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.delete_reminder_rule(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_org_manager((select org_id from public.reminder_rules where id = requested_id)) then
    raise exception 'Only managers can edit reminders.' using errcode = '42501';
  end if;
  update public.outbound_messages set status = 'cancelled', error = 'Reminder deleted.'
  where reminder_rule_id = requested_id and status = 'queued';
  delete from public.reminder_rules where id = requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.disconnect_my_calendar()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update private.calendar_connections set status = 'disconnecting', updated_at = now()
  where user_id = auth.uid();
  delete from private.calendar_busy where user_id = auth.uid();
  if not exists (select 1 from private.calendar_event_links where user_id = auth.uid()) then
    delete from private.calendar_sync_queue where user_id = auth.uid();
    delete from private.calendar_connections where user_id = auth.uid();
    return;
  end if;
  delete from private.calendar_sync_queue where user_id = auth.uid();
  perform private.queue_calendar_sync(auth.uid(), l.source_kind, l.source_id)
  from private.calendar_event_links l where l.user_id = auth.uid();
end
$function$;

CREATE OR REPLACE FUNCTION public.duplicate_project_media(requested_media uuid, requested_copy uuid, requested_project uuid, expected_key text, requested_attempt uuid, commit_copy boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  media_org uuid := (select org_id from public.job_media where id = requested_media);
  destination_org uuid := private.org_of_project(requested_project);
begin
  if media_org is not null and destination_org is not null and media_org <> destination_org then
    raise exception 'Photos can only be copied within one company.' using errcode = '42501';
  end if;
  perform private.set_acting_org(coalesce(media_org, destination_org));
  return private.duplicate_project_media__unscoped(
    requested_media, requested_copy, requested_project, expected_key,
    requested_attempt, commit_copy);
end
$function$;

CREATE OR REPLACE FUNCTION public.duplicate_proposal(requested_id uuid, requested_lead uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_quote public.quotes%rowtype;
  target_lead public.leads%rowtype;
  copy_id uuid := gen_random_uuid();
  sums record;
begin
  select * into source_quote from public.quotes where id = requested_id;
  if not found then
    raise exception 'Proposal not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(source_quote.org_id) then
    raise exception 'Only managers can copy proposals.' using errcode = '42501';
  end if;
  select * into target_lead from public.leads
  where id = coalesce(requested_lead, source_quote.lead_id) for update;
  if not found or target_lead.org_id <> source_quote.org_id then
    raise exception 'Deal not found.' using errcode = 'P0002';
  end if;
  perform private.set_acting_org(source_quote.org_id);
  select * into sums from private.line_item_totals(source_quote.line_items, source_quote.tax_rate_percent,
    source_quote.discount_percent, source_quote.discount_cents);

  insert into public.quotes (
    id, lead_id, name, status, amount_cents, tax_cents, source, line_items, tax_rate_percent,
    deposit_percent, deposit_cents, intro, terms, template_id, include_company_documents,
    packages, selected_package_id, discount_percent, discount_cents, valid_until,
    metadata, created_at, updated_at)
  values (
    copy_id, target_lead.id,
    left(case when target_lead.id = source_quote.lead_id then source_quote.name || ' (copy)' else source_quote.name end, 120),
    'draft', sums.total_cents, sums.tax_cents, 'proposal', source_quote.line_items,
    source_quote.tax_rate_percent, source_quote.deposit_percent, source_quote.deposit_cents,
    source_quote.intro, source_quote.terms, source_quote.template_id, source_quote.include_company_documents,
    source_quote.packages, source_quote.selected_package_id, source_quote.discount_percent,
    source_quote.discount_cents,
    case when source_quote.valid_until is null then null
      else (now() at time zone coalesce(
        (select nullif(o.timezone, '') from public.organizations o where o.id = source_quote.org_id),
        'America/Toronto'))::date + 30 end,
    jsonb_build_object('created_by', auth.uid(), 'copied_from', source_quote.id), now(), now());

  insert into public.document_assets (
    document_kind, document_id, kind, name, storage_path, mime_type, byte_size, position, created_by)
  select 'proposal', copy_id, a.kind, a.name, a.storage_path, a.mime_type, a.byte_size, a.position, a.created_by
  from public.document_assets a
  where a.document_kind = 'proposal' and a.document_id = source_quote.id;

  if target_lead.status in ('new', 'contacted', 'estimate_scheduled') then
    update public.leads set status = 'estimated', updated_at = now() where id = target_lead.id;
  end if;
  return copy_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.edit_photo_details(requested_project_id uuid, requested_media_id uuid, expected_revision text, requested_revision uuid, requested_description text, requested_tags text[])
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.edit_photo_details(requested_project_id, requested_media_id,
    expected_revision, requested_revision, requested_description, requested_tags);
$function$;

CREATE OR REPLACE FUNCTION public.edit_team_profile(requested_user uuid, requested_name text, requested_phone text, requested_job_title text, expected_updated_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  shared_org uuid;
begin
  select m.org_id into shared_org
  from public.org_members m
  where m.user_id = requested_user
    and private.org_role(m.org_id) in ('owner', 'admin')
  limit 1;
  if shared_org is null and auth.uid() is not null then
    raise exception 'Admin access required.' using errcode = '42501';
  end if;
  perform private.set_acting_org(shared_org);
  return private.edit_team_profile__unscoped(
    requested_user, requested_name, requested_phone, requested_job_title, expected_updated_at);
end
$function$;

CREATE OR REPLACE FUNCTION public.ensure_lead_clock_in_job(requested_lead_id uuid)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org((select org_id from public.leads where id = requested_lead_id));
  return private.ensure_lead_clock_in_job__unscoped(requested_lead_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.find_customer_matches(requested_emails text[], requested_phones text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can import customers.' using errcode = '42501';
  end if;
  if coalesce(cardinality(requested_emails), 0) > 10000 or coalesce(cardinality(requested_phones), 0) > 10000 then
    raise exception 'Check up to 10,000 rows at a time.' using errcode = '22023';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', c.id, 'name', c.name, 'email', lower(btrim(c.email)),
      'phoneKey', private.phone_match_key(c.phone)))
    from public.contacts c
    where c.org_id = company and c.kind = 'customer'
      and (lower(btrim(c.email)) = any(coalesce(requested_emails, '{}'))
        or private.phone_match_key(c.phone) = any(coalesce(requested_phones, '{}')))), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_appointments(range_start timestamp with time zone, range_end timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see appointments.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', a.id, 'projectId', a.project_id, 'title', a.title, 'kind', a.kind, 'startsAt', a.starts_at,
      'endsAt', a.ends_at, 'assignedTo', a.assigned_to, 'assigneeName', e.full_name,
      'location', a.location, 'notes', a.notes, 'status', a.status,
      'projectName', d.name, 'projectAddress', d.address,
      'messageRuleIds', a.message_rule_ids) order by a.starts_at)
    from public.appointments a
    left join public.employees e on e.id = a.assigned_to
    left join public.project_directory d on d.id = a.project_id
    where a.org_id = company and a.starts_at < range_end and a.ends_at > range_start
  ), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_booking_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  s private.booking_settings%rowtype;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see availability.' using errcode = '42501';
  end if;
  select * into s from private.booking_settings where org_id = company;
  return jsonb_build_object(
    'bufferMinutes', coalesce(s.buffer_minutes, 0), 'travelMinutes', coalesce(s.travel_minutes, 30),
    'people', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id, 'name', coalesce(nullif(btrim(e.full_name), ''), e.email, 'Team member'),
        'takesBookings', coalesce(a.takes_bookings, false), 'hours', coalesce(a.hours, '[]'::jsonb),
        'maxPerDay', a.max_per_day,
        'calendarConnected', exists (
          select 1 from private.calendar_connections c where c.user_id = e.id and c.status = 'connected'))
        order by lower(coalesce(nullif(btrim(e.full_name), ''), e.email)))
      from public.org_members m
      join public.employees e on e.id = m.user_id
      left join private.team_availability a on a.org_id = company and a.user_id = e.id
      where m.org_id = company and m.is_active), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_company_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
  manager boolean;
  result jsonb;
begin
  if not private.is_org_member(company) then
    raise exception 'You do not have access to this company.' using errcode = '42501';
  end if;
  manager := private.is_org_manager(company);

  select jsonb_build_object(
    'company', jsonb_build_object(
      'id', o.id,
      'name', o.name, 'trade', o.trade, 'phone', o.phone, 'address', o.address,
      'timezone', o.timezone, 'created_at', o.created_at,
      'logo_path', o.settings ->> 'logo_path', 'brand_color', o.settings ->> 'brand_color',
      'proposal_page', coalesce(o.settings -> 'proposal_page', '{}'::jsonb)),
    'my_role', private.org_role(company),
    'can_edit', coalesce(private.org_role(company) in ('owner', 'admin'), false),
    'is_manager', manager,
    'team', (
      select jsonb_build_object(
        'active', count(*) filter (where m.is_active),
        'inactive', count(*) filter (where not m.is_active),
        'owners', count(*) filter (where m.is_active and m.role = 'owner'),
        'admins', count(*) filter (where m.is_active and m.role = 'admin'),
        'managers', count(*) filter (where m.is_active and m.role = 'manager'),
        'crew', count(*) filter (where m.is_active and m.role = 'crew'))
      from public.org_members m where m.org_id = company),
    'integrations', case when manager then jsonb_build_object(
      'dripjobs', (
        select jsonb_build_object(
          'events', count(*),
          'events_30d', count(*) filter (where e.received_at > now() - interval '30 days'),
          'failed_30d', count(*) filter (where e.processing_status = 'failed' and e.received_at > now() - interval '30 days'),
          'last_received_at', max(e.received_at))
        from private.integration_events e
        where e.org_id = company and e.provider = 'dripjobs'),
      'companycam', (
        select jsonb_build_object('photos', count(*), 'last_imported_at', max(m.created_at))
        from public.job_media m
        where m.org_id = company and m.source_provider = 'companycam'),
      'app_photos', (
        select jsonb_build_object('photos', count(*), 'last_uploaded_at', max(m.created_at))
        from public.job_media m
        where m.org_id = company and m.source_provider = 'app'))
    end)
  into result
  from public.organizations o
  where o.id = company;

  return result;
end
$function$;

CREATE OR REPLACE FUNCTION public.get_contact_project_records(contact_uuid uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with contact_leads as materialized(select id,contact_id,dripjobs_deal_id,status,source,address,city,province,postal_code,created_at,updated_at,metadata from public.leads where contact_id=contact_uuid),
contact_jobs as(
 select j.id,j.contact_id,j.lead_id,j.name,j.status,j.contract_amount_cents,j.formatted_address,j.address_line_1,j.city,j.province,j.postal_code,j.started_on,j.created_at,j.updated_at,j.is_feed_visible,j.source,
 case when q.id is not null then jsonb_build_object('id',q.id,'lead_id',q.lead_id,'dripjobs_proposal_id',q.dripjobs_proposal_id,'status',q.status,'accepted_at',q.accepted_at) end accepted_quote
 from public.jobs j left join public.quotes q on q.id=j.accepted_quote_id where j.contact_id=contact_uuid or j.lead_id in(select id from contact_leads)
)
select jsonb_build_object('leads',coalesce((select jsonb_agg(to_jsonb(l) order by updated_at desc,id) from contact_leads l),'[]'::jsonb),'jobs',coalesce((select jsonb_agg(to_jsonb(j) order by updated_at desc,id) from contact_jobs j),'[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_contact_thread(requested_contact uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := (select org_id from public.contacts where id = requested_contact);
begin
  if company is null then
    return null;
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can read messages.' using errcode = '42501';
  end if;
  return private.thread(company, null, requested_contact);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_contacts_page(search_text text DEFAULT ''::text, page_number integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with visible_jobs as (
 select j.*,q.status as quote_status,q.accepted_at,coalesce(q.lead_id,j.lead_id) as project_lead_id,
 coalesce(coalesce(q.lead_id,j.lead_id)::text,j.id::text) as project_key
 from public.jobs j left join public.quotes q on q.id=j.accepted_quote_id
 where j.contact_id is not null and j.is_feed_visible is distinct from false
), ranked as (
 select v.*,
 row_number() over (partition by contact_id,project_key order by (quote_status is distinct from 'superseded') desc,accepted_at desc nulls last,updated_at desc nulls last,id) as canonical_rank,
 row_number() over (partition by contact_id,project_key order by (status not in ('archived','cancelled')) desc,updated_at desc nulls last,id) as fallback_rank
 from visible_jobs v
), good_canonical as (
 select * from ranked where canonical_rank=1 and quote_status is distinct from 'superseded' and status not in ('archived','cancelled')
), chosen as (
 select * from good_canonical
 union all
 select r.* from ranked r where fallback_rank=1 and not exists(select 1 from good_canonical g where g.contact_id=r.contact_id and g.project_key=r.project_key)
), projects as (
 -- Preserve existing contact-list address derivation; no project profile edits.
 select j.contact_id,j.id,'job' as kind,coalesce(j.updated_at,j.created_at) as activity,
 nullif(trim(concat_ws(', ',nullif(trim(j.city),''),nullif(trim(j.province),''),nullif(trim(j.postal_code),''))),'') as address
 from chosen j
 union all
 select l.contact_id,l.id,'lead',coalesce(l.updated_at,l.created_at),
 coalesce(nullif(trim(l.address),''),nullif(trim(concat_ws(', ',nullif(trim(l.city),''),nullif(trim(l.province),''),nullif(trim(l.postal_code),''))),''))
 from public.leads l where not exists(select 1 from chosen j where j.contact_id=l.contact_id and j.project_lead_id=l.id)
), counts as (
 select contact_id,count(*) filter(where kind='job') as jobs,count(*) filter(where kind='lead') as leads from projects group by contact_id
), latest as (
 select distinct on(contact_id) contact_id,address,activity from projects order by contact_id,activity desc nulls last,(kind='job') desc,id
), summaries as (
 select c.id,coalesce(nullif(trim(c.name),''),'Unnamed contact') as name,nullif(trim(c.email),'') as email,nullif(trim(c.phone),'') as phone,
 case when l.contact_id is not null then l.address else nullif(trim(c.metadata->>'address'),'') end as address,
 coalesce(n.jobs,0) as jobs,coalesce(n.leads,0) as leads,coalesce(l.activity,c.updated_at,c.created_at,'1970-01-01'::timestamptz) as activity
 from public.contacts c left join counts n on n.contact_id=c.id left join latest l on l.contact_id=c.id where c.kind='customer'
), matched as materialized (
 select * from summaries s where trim(coalesce(search_text,''))='' or exists(select 1 from unnest(array[s.name,s.email,s.phone,s.address]) v where strpos(lower(coalesce(v,'')),lower(trim(search_text)))>0)
), totals as(select count(*) as total from matched), page as (
 select * from matched order by activity desc,name collate "en-CA-x-icu",id limit 50
 offset (least(greatest(coalesce(page_number,1),1),greatest(1,((select total from totals)+49)/50))-1)*50
)
select jsonb_build_object('total',(select total from totals),'rows',coalesce((select jsonb_agg(jsonb_build_object(
 'id',id,'name',name,'email',email,'phone',phone,'address',address,'jobCount',jobs,'leadCount',leads,'projectCount',jobs+leads,'lastActivityAt',activity)
 order by activity desc,name collate "en-CA-x-icu",id) from page),'[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_conversation(requested_conversation uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := (select org_id from public.conversations where id = requested_conversation);
begin
  if company is null then
    return null;
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can read messages.' using errcode = '42501';
  end if;
  return private.thread(company, requested_conversation, null);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_crew_pay_history(employee uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
select coalesce(jsonb_agg(jsonb_build_object('id',id,'user_id',employee_id,'hourly_rate',hourly_rate_cents::double precision/100,'effective_from',effective_from) order by effective_from desc),'[]'::jsonb) from public.employee_pay_rates where employee_id=employee;
$function$;

CREATE OR REPLACE FUNCTION public.get_crew_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can manage crews.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'crews', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', c.id, 'name', c.name, 'color', c.color, 'leadId', c.lead_employee_id,
        'memberIds', coalesce((
          select jsonb_agg(m.employee_id order by (m.employee_id = c.lead_employee_id) desc, e.full_name)
          from public.crew_members m join public.employees e on e.id = m.employee_id
          where m.crew_id = c.id), '[]'::jsonb))
        order by lower(c.name))
      from public.crews c where c.org_id = company), '[]'::jsonb),
    'team', coalesce((
      select jsonb_agg(jsonb_build_object('id', e.id, 'name', coalesce(e.full_name, e.email))
        order by coalesce(e.full_name, e.email))
      from public.org_members m join public.employees e on e.id = m.user_id
      where m.org_id = company and m.is_active and e.is_active), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_crew_summary(calculated_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with work as (
 select employee_id,sum(greatest(0,extract(epoch from(date_trunc('milliseconds',case when status='active' then calculated_at else coalesce(ended_at,calculated_at) end)-date_trunc('milliseconds',started_at)))/3600))::double precision hours,max(started_at) last_activity
 from public.time_entries where started_at>=calculated_at-interval '720 hours' or status='active' group by employee_id
), assigned as(select employee_id,count(*) n from public.job_assignments where status='active' group by employee_id)
select coalesce(jsonb_agg(jsonb_build_object('userId',e.id,'name',coalesce(e.full_name,e.email,'Unknown'),'email',e.email,'role',e.role,'isActive',e.is_active,
'loggedHours',coalesce(w.hours,0),'lastActivity',w.last_activity,'assignedCount',coalesce(a.n,0),'currentPayRate',r.hourly_rate_cents::double precision/100) order by e.full_name nulls last,e.id),'[]'::jsonb)
from public.employees e left join work w on w.employee_id=e.id left join assigned a on a.employee_id=e.id left join lateral(select hourly_rate_cents from public.employee_pay_rates r where r.employee_id=e.id and r.effective_from<=(calculated_at at time zone 'UTC')::date order by effective_from desc limit 1)r on true;
$function$;

CREATE OR REPLACE FUNCTION public.get_customer_list(search_text text DEFAULT ''::text, filters jsonb DEFAULT '{}'::jsonb, sort_key text DEFAULT 'activity'::text, sort_desc boolean DEFAULT true, page_number integer DEFAULT 1, page_size integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with company as materialized (
  select private.home_org_id() as id
), args as materialized (
  select
    lower(btrim(coalesce(search_text, ''))) as search,
    lower(nullif(btrim(filters ->> 'source'), '')) as source,
    coalesce(filters ->> 'salesperson' = 'none', false) as unassigned,
    case when filters ->> 'salesperson' ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      then (filters ->> 'salesperson')::uuid end as salesperson,
    nullif(filters ->> 'status', '') as status,
    case when filters ->> 'createdFrom' ~ '^\d{4}-\d{2}-\d{2}$' then (filters ->> 'createdFrom')::date end as created_from,
    case when filters ->> 'createdTo' ~ '^\d{4}-\d{2}-\d{2}$' then (filters ->> 'createdTo')::date end as created_to,
    least(greatest(coalesce(page_size, 50), 1), 2000) as size
), visible_jobs as (
  select j.*, q.status as quote_status, q.accepted_at, coalesce(q.lead_id, j.lead_id) as project_lead_id,
    coalesce(coalesce(q.lead_id, j.lead_id)::text, j.id::text) as project_key
  from public.jobs j left join public.quotes q on q.id = j.accepted_quote_id
  where j.org_id = (select id from company) and j.contact_id is not null
    and j.is_feed_visible is distinct from false
), ranked as (
  select v.*,
    row_number() over (partition by contact_id, project_key
      order by (quote_status is distinct from 'superseded') desc, accepted_at desc nulls last, updated_at desc nulls last, id) as canonical_rank,
    row_number() over (partition by contact_id, project_key
      order by (status not in ('archived', 'cancelled')) desc, updated_at desc nulls last, id) as fallback_rank
  from visible_jobs v
), good_canonical as (
  select * from ranked
  where canonical_rank = 1 and quote_status is distinct from 'superseded' and status not in ('archived', 'cancelled')
), chosen as (
  select * from good_canonical
  union all
  select r.* from ranked r
  where fallback_rank = 1
    and not exists (select 1 from good_canonical g where g.contact_id = r.contact_id and g.project_key = r.project_key)
), projects as (
  select j.contact_id, j.id, 'job' as kind, coalesce(j.updated_at, j.created_at) as activity,
    nullif(trim(concat_ws(', ', nullif(trim(j.city), ''), nullif(trim(j.province), ''), nullif(trim(j.postal_code), ''))), '') as address
  from chosen j
  union all
  select l.contact_id, l.id, 'lead', coalesce(l.updated_at, l.created_at),
    coalesce(nullif(trim(l.address), ''),
      nullif(trim(concat_ws(', ', nullif(trim(l.city), ''), nullif(trim(l.province), ''), nullif(trim(l.postal_code), ''))), ''))
  from public.leads l
  where l.org_id = (select id from company)
    and not exists (select 1 from chosen j where j.contact_id = l.contact_id and j.project_lead_id = l.id)
), counts as (
  select contact_id, count(*) filter (where kind = 'job') as jobs, count(*) filter (where kind = 'lead') as leads
  from projects group by contact_id
), latest as (
  select distinct on (contact_id) contact_id, address, activity
  from projects order by contact_id, activity desc nulls last, (kind = 'job') desc, id
), deals as (
  select l.contact_id,
    count(*) filter (where l.status not in ('won', 'cancelled', 'lost')) as open_deals,
    bool_or(l.status = 'lost') as any_lost,
    array_agg(distinct lower(btrim(l.source))) filter (where nullif(btrim(l.source), '') is not null) as sources,
    array_agg(distinct ds.salesperson_id) filter (where ds.salesperson_id is not null) as salespeople,
    (array_agg(btrim(l.source) order by l.created_at desc)
      filter (where nullif(btrim(l.source), '') is not null))[1] as latest_source,
    (array_agg(ds.salesperson_id order by (l.status not in ('won', 'cancelled', 'lost')) desc, l.created_at desc)
      filter (where ds.salesperson_id is not null))[1] as salesperson_id
  from public.leads l
  left join public.deal_settings ds on ds.record_id = l.id
  where l.org_id = (select id from company)
  group by l.contact_id
), summaries as (
  select c.id, coalesce(nullif(trim(c.name), ''), 'Unnamed contact') as name,
    nullif(trim(c.email), '') as email, nullif(trim(c.phone), '') as phone,
    case when l.contact_id is not null then l.address else nullif(trim(c.metadata ->> 'address'), '') end as address,
    coalesce(n.jobs, 0) as jobs, coalesce(n.leads, 0) as leads,
    coalesce(d.open_deals, 0) as open_deals, coalesce(d.any_lost, false) as any_lost,
    d.sources, d.salespeople, d.salesperson_id,
    coalesce(d.latest_source, nullif(btrim(c.metadata ->> 'lead_source'), '')) as source,
    c.created_at,
    coalesce(l.activity, c.updated_at, c.created_at, '1970-01-01'::timestamptz) as activity
  from public.contacts c
  left join counts n on n.contact_id = c.id
  left join latest l on l.contact_id = c.id
  left join deals d on d.contact_id = c.id
  where c.org_id = (select id from company) and c.kind = 'customer'
), matched as materialized (
  select s.* from summaries s cross join args a
  where (a.search = '' or exists (
      select 1 from unnest(array[s.name, s.email, s.phone, s.address]) v
      where strpos(lower(coalesce(v, '')), a.search) > 0))
    and (a.source is null or a.source = any(coalesce(s.sources, '{}')) or a.source = lower(coalesce(s.source, '')))
    and (not a.unassigned or s.salespeople is null)
    and (a.salesperson is null or a.salesperson = any(coalesce(s.salespeople, '{}')))
    and (a.status is null
      or (a.status = 'open' and s.open_deals > 0)
      or (a.status = 'customer' and s.jobs > 0)
      or (a.status = 'lost' and s.any_lost and s.open_deals = 0 and s.jobs = 0))
    and (a.created_from is null or (s.created_at at time zone 'America/Toronto')::date >= a.created_from)
    and (a.created_to is null or (s.created_at at time zone 'America/Toronto')::date <= a.created_to)
), totals as (
  select count(*) as total from matched
), ordered as (
  select m.*, row_number() over (order by
      (case when sort_key = 'name' and not sort_desc then m.name end) collate "en-CA-x-icu" asc,
      (case when sort_key = 'name' and sort_desc then m.name end) collate "en-CA-x-icu" desc,
      case when sort_key = 'created' and not sort_desc then m.created_at end asc,
      case when sort_key = 'created' and sort_desc then m.created_at end desc,
      case when sort_key = 'deals' and not sort_desc then m.leads end asc,
      case when sort_key = 'deals' and sort_desc then m.leads end desc,
      case when sort_key = 'jobs' and not sort_desc then m.jobs end asc,
      case when sort_key = 'jobs' and sort_desc then m.jobs end desc,
      case when sort_key = 'activity' and not sort_desc then m.activity end asc,
      m.activity desc, m.name collate "en-CA-x-icu", m.id) as seq
  from matched m
), bounds as (
  select a.size,
    (least(greatest(coalesce(page_number, 1), 1), greatest(1, ((select total from totals) + a.size - 1) / a.size)) - 1)
      * a.size as skip
  from args a
), page as (
  select o.* from ordered o, bounds b where o.seq > b.skip and o.seq <= b.skip + b.size
)
select jsonb_build_object(
  'total', (select total from totals),
  'rows', coalesce((select jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.name, 'email', p.email, 'phone', p.phone, 'address', p.address,
      'jobCount', p.jobs, 'leadCount', p.leads, 'openDealCount', p.open_deals,
      'projectCount', p.jobs + p.leads, 'source', p.source,
      'salespersonId', p.salesperson_id,
      'salespersonName', (select coalesce(e.full_name, e.email) from public.employees e where e.id = p.salesperson_id),
      'createdAt', p.created_at, 'lastActivityAt', p.activity)
    order by p.seq) from page p), '[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_customer_list_options()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_member(company) then
    raise exception 'You do not have access to this company.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'company', (select jsonb_build_object('id', o.id, 'name', o.name)
      from public.organizations o where o.id = company),
    'sources', coalesce((select jsonb_agg(x.source order by lower(x.source))
      from (
        select distinct on (lower(s.source)) s.source
        from (
          select btrim(l.source) as source from public.leads l
          where l.org_id = company and nullif(btrim(l.source), '') is not null
          union all
          select btrim(c.metadata ->> 'lead_source') from public.contacts c
          where c.org_id = company and c.kind = 'customer' and nullif(btrim(c.metadata ->> 'lead_source'), '') is not null
        ) s
        order by lower(s.source), s.source
      ) x), '[]'::jsonb),
    'team', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'name', coalesce(e.full_name, e.email))
        order by coalesce(e.full_name, e.email))
      from public.org_members m join public.employees e on e.id = m.user_id
      where m.org_id = company and m.is_active), '[]'::jsonb),
    'stages', coalesce((select jsonb_agg(jsonb_build_object(
        'id', s.id, 'name', s.name, 'dripsEnabled', s.drips_enabled) order by s.position)
      from public.pipeline_stages s
      where s.org_id = company and s.pipeline = 'sales' and not s.is_closed), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_customer_portal_token(requested_contact uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := (select org_id from public.contacts where id = requested_contact and kind = 'customer');
begin
  if company is null then
    raise exception 'Customer not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can share the customer portal.' using errcode = '42501';
  end if;
  insert into public.customer_portals (contact_id, org_id, token)
  values (requested_contact, company, private.new_public_token())
  on conflict (contact_id) do nothing;
  return (select token from public.customer_portals where contact_id = requested_contact);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_deal_drips(requested_record uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.org_of_project(requested_record);
  stage public.pipeline_stages%rowtype;
  vals jsonb;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see drips.' using errcode = '42501';
  end if;
  select * into stage from public.pipeline_stages where id = private.current_pipeline_stage(requested_record);
  vals := private.placeholder_values(requested_record, company, null, null, false);
  return jsonb_build_object(
    'paused', coalesce((select drips_paused from public.deal_settings where record_id = requested_record), false),
    'stage', case when stage.id is null then null
      else jsonb_build_object('id', stage.id, 'name', stage.name, 'dripsEnabled', stage.drips_enabled) end,
    'upcoming', coalesce((
      select jsonb_agg(jsonb_build_object(
          'id', m.id, 'channel', m.channel,
          'subject', private.render_placeholders(m.subject, vals),
          'body', left(private.render_placeholders(m.body, vals), 280),
          'scheduledFor', m.scheduled_for)
        order by m.scheduled_for)
      from public.outbound_messages m
      where m.record_id = requested_record and m.status = 'queued' and m.drip_step_id is not null), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_deal_overview(requested_record uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.org_of_project(requested_record);
  lead_row public.leads%rowtype;
  job_row public.jobs%rowtype;
  deal_lead uuid;
  stage public.pipeline_stages%rowtype;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can open deals.' using errcode = '42501';
  end if;
  select * into job_row from public.jobs where id = requested_record;
  if found then
    deal_lead := job_row.lead_id;
  else
    deal_lead := requested_record;
  end if;
  select * into lead_row from public.leads where id = deal_lead;
  select * into stage from public.pipeline_stages where id = private.current_pipeline_stage(requested_record);

  return (select jsonb_build_object(
    'id', requested_record,
    'kind', case when job_row.id is null then 'lead' else 'job' end,
    'leadId', deal_lead,
    'name', coalesce(job_row.name, c.name, 'Unnamed lead'),
    'source', lead_row.source,
    'address', coalesce(job_row.formatted_address, job_row.address_line_1, lead_row.address),
    'createdAt', coalesce(job_row.created_at, lead_row.created_at),
    'valueCents', coalesce(job_row.contract_amount_cents, (
      select q.amount_cents from public.quotes q where q.lead_id = deal_lead and q.status <> 'superseded'
      order by (q.status in ('sent', 'accepted')) desc, q.updated_at desc limit 1)),
    'contact', jsonb_build_object('id', c.id, 'name', c.name, 'email', c.email, 'phone', c.phone),
    'stage', case when stage.id is null then null
      else jsonb_build_object('id', stage.id, 'name', stage.name, 'pipeline', stage.pipeline) end,
    'stages', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name) order by s.position)
      from public.pipeline_stages s
      where s.org_id = company and s.pipeline = coalesce(stage.pipeline, case when job_row.id is null then 'sales' else 'jobs' end)), '[]'::jsonb),
    'settings', jsonb_build_object(
      'salespersonId', ds.salesperson_id, 'projectManagerId', ds.project_manager_id,
      'dripsPaused', coalesce(ds.drips_paused, false)),
    'nextDrip', (
      select jsonb_build_object('channel', m.channel, 'subject', m.subject, 'body', left(m.body, 160),
        'scheduledFor', m.scheduled_for)
      from public.outbound_messages m
      where m.record_id = requested_record and m.status = 'queued' and m.drip_step_id is not null
      order by m.scheduled_for limit 1),
    'notes', coalesce((select jsonb_agg(jsonb_build_object(
        'id', n.id, 'body', n.body, 'createdAt', n.created_at, 'authorName', e.full_name)
        order by n.created_at desc)
      from public.project_notes n left join public.employees e on e.id = n.created_by
      where n.project_id in (requested_record, deal_lead)), '[]'::jsonb),
    'messages', coalesce((select jsonb_agg(jsonb_build_object(
        'id', m.id, 'channel', m.channel, 'subject', m.subject, 'body', m.body, 'status', m.status,
        'error', m.error, 'at', coalesce(m.sent_at, m.scheduled_for), 'isDrip', m.drip_step_id is not null)
        order by coalesce(m.sent_at, m.scheduled_for) desc)
      from public.outbound_messages m
      where m.record_id in (requested_record, deal_lead) and m.status <> 'cancelled'), '[]'::jsonb),
    'proposals', coalesce((select jsonb_agg(jsonb_build_object(
        'id', q.id, 'name', q.name, 'status', q.status, 'amountCents', q.amount_cents, 'sentAt', q.sent_at)
        order by q.created_at desc)
      from public.quotes q where q.lead_id = deal_lead and q.status <> 'superseded'
        and q.source not in ('app', 'calculator')), '[]'::jsonb),
    'appointments', coalesce((select jsonb_agg(jsonb_build_object(
        'id', a.id, 'title', a.title, 'startsAt', a.starts_at, 'status', a.status, 'assigneeName', e.full_name)
        order by a.starts_at desc)
      from public.appointments a left join public.employees e on e.id = a.assigned_to
      where a.project_id in (requested_record, deal_lead)), '[]'::jsonb),
    'invoices', case when job_row.id is null then '[]'::jsonb else public.get_invoices(job_row.id) end,
    'team', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'name', coalesce(e.full_name, e.email))
        order by e.full_name)
      from public.org_members om join public.employees e on e.id = om.user_id
      where om.org_id = company and om.is_active), '[]'::jsonb))
  from (select 1) one
  left join public.contacts c on c.id = coalesce(job_row.contact_id, lead_row.contact_id)
  left join public.deal_settings ds on ds.record_id = requested_record);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_deals_page(search_text text DEFAULT ''::text, page_number integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with matched as materialized (
 select l.id,l.updated_at,l.created_at,l.address,l.postal_code,l.source,l.normalized_channel,
 coalesce(l.dripjobs_sales_deal_id,l.dripjobs_deal_id,l.id::text) as deal_id,
 coalesce(nullif(trim(c.name),''),'Unnamed lead') as name,c.email,c.phone,j.job
 from public.leads l left join public.contacts c on c.id=l.contact_id
 left join lateral (
  select jsonb_build_object('jobId',j.id,'jobName',j.name,'status',j.status) as job
  from public.quotes q join public.jobs j on j.accepted_quote_id=q.id
  where q.lead_id=l.id and j.is_feed_visible is distinct from false and q.status is distinct from 'superseded'
  order by q.accepted_at desc nulls last,coalesce(q.updated_at,j.updated_at) desc nulls last,j.id asc limit 1
 ) j on true
 where trim(coalesce(search_text,''))='' or exists (
  select 1 from unnest(array[c.name,c.email,c.phone,l.address,l.postal_code,
    coalesce(l.dripjobs_sales_deal_id,l.dripjobs_deal_id,l.id::text),l.source,j.job->>'jobName',j.job->>'status']) v
  where strpos(lower(coalesce(v,'')),lower(trim(search_text)))>0
 )
), totals as (select count(*) as total from matched), page as (
 select * from matched order by updated_at desc,id asc limit 50
 offset (least(greatest(coalesce(page_number,1),1),greatest(1,((select total from totals)+49)/50))-1)*50
)
select jsonb_build_object('total',(select total from totals),'rows',coalesce((select jsonb_agg(jsonb_build_object(
 'leadId',id,'dealId',deal_id,'name',name,'email',email,'phone',phone,'address',address,'postalCode',postal_code,
 'rawLeadSource',source,'normalizedChannel',normalized_channel,'updatedAt',coalesce(updated_at,created_at),'job',job,
 'media','[]'::jsonb,'mediaCount',0) order by updated_at desc,id asc) from page),'[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_drip_preview_records(requested_pipeline text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can preview drips.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name) order by r.updated_at desc)
    from (
      select l.id, coalesce(nullif(btrim(c.name), ''), 'Unnamed lead') as name, l.updated_at
      from public.leads l
      left join public.contacts c on c.id = l.contact_id
      where requested_pipeline = 'sales' and l.org_id = company and l.status not in ('won', 'cancelled')
      union all
      select j.id, j.name, j.updated_at
      from public.jobs j
      where requested_pipeline = 'jobs' and j.org_id = company
        and j.status in ('scheduled', 'active', 'completed')
        and j.archived_at is null and j.is_feed_visible is not false
      order by updated_at desc
      limit 40
    ) r
  ), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_drip_settings(requested_pipeline text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see drips.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', s.id, 'name', s.name, 'isClosed', s.is_closed, 'dripsEnabled', s.drips_enabled,
      'recordStatus', s.record_status,
      'steps', coalesce((select jsonb_agg(jsonb_build_object(
          'id', d.id, 'delayMinutes', d.delay_minutes, 'channel', d.channel,
          'subject', d.subject, 'body', d.body, 'enabled', d.is_enabled)
          order by d.delay_minutes, d.position)
        from public.drip_steps d where d.stage_id = s.id), '[]'::jsonb))
      order by s.position)
    from public.pipeline_stages s
    where s.org_id = company and s.pipeline = requested_pipeline
  ), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_earlier_messages(requested_conversation uuid, requested_contact uuid, requested_before timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce(
    (select org_id from public.conversations where id = requested_conversation),
    (select org_id from public.contacts where id = requested_contact));
  conversation uuid;
  customer uuid;
begin
  if company is null or requested_before is null then
    return '[]'::jsonb;
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can read messages.' using errcode = '42501';
  end if;
  select v.id, coalesce(v.contact_id, requested_contact) into conversation, customer
  from (select 1) x
  left join public.conversations v on v.id = requested_conversation
    or (requested_conversation is null and v.org_id = company and v.contact_id = requested_contact);
  return private.thread_items(company, customer, conversation, requested_before);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_home_company()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('id', o.id, 'name', o.name, 'slug', o.slug,
    'logoPath', o.settings ->> 'logo_path', 'brandColor', o.settings ->> 'brand_color')
  from public.organizations o
  where o.id = private.home_org_id()
$function$;

CREATE OR REPLACE FUNCTION public.get_inbox(requested_filter text DEFAULT 'all'::text, requested_search text DEFAULT NULL::text, requested_limit integer DEFAULT 300)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  term text := nullif(btrim(requested_search), '');
  digits text := nullif(regexp_replace(coalesce(requested_search, ''), '\D', '', 'g'), '');
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can open the inbox.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'unreadCount', (select count(*) from public.conversations
      where org_id = company and is_unread and last_message_at is not null),
    'conversations', coalesce((
      select jsonb_agg(jsonb_build_object(
          'id', v.id, 'contactId', v.contact_id, 'name', coalesce(nullif(btrim(v.contact_name), ''), v.name),
          'handle', coalesce(v.handle, nullif(btrim(v.contact_phone), ''), nullif(btrim(v.contact_email), '')),
          'preview', v.last_message_preview, 'channel', v.last_message_channel,
          'direction', v.last_message_direction, 'at', v.last_message_at, 'isUnread', v.is_unread)
        order by v.is_unread desc, v.last_message_at desc)
      from (
        select c.*, ct.name as contact_name, ct.phone as contact_phone, ct.email as contact_email
        from public.conversations c
        left join public.contacts ct on ct.id = c.contact_id
        where c.org_id = company and c.last_message_at is not null
          and case requested_filter
            when 'unread' then c.is_unread
            when 'sms' then exists (select 1 from public.conversation_messages cm
                where cm.conversation_id = c.id and cm.channel = 'sms')
              or exists (select 1 from public.outbound_messages m where m.conversation_id = c.id and m.channel = 'sms')
            when 'email' then exists (select 1 from public.conversation_messages cm
                where cm.conversation_id = c.id and cm.channel = 'email')
              or exists (select 1 from public.outbound_messages m where m.conversation_id = c.id and m.channel = 'email')
            when 'calls' then exists (select 1 from public.conversation_messages cm
                where cm.conversation_id = c.id and cm.channel = 'call')
            else true end
          and (term is null
            or ct.name ilike '%' || term || '%' or c.name ilike '%' || term || '%'
            or ct.email ilike '%' || term || '%' or c.handle ilike '%' || term || '%'
            or c.last_message_preview ilike '%' || term || '%'
            or (length(digits) >= 3 and regexp_replace(coalesce(ct.phone, c.handle, ''), '\D', '', 'g') like '%' || digits || '%'))
        order by c.is_unread desc, c.last_message_at desc
        limit least(greatest(coalesce(requested_limit, 300), 1), 3000)
      ) v
    ), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_invoices(requested_job uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce((select org_id from public.jobs where id = requested_job), private.home_org_id());
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see invoices.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', i.id, 'jobId', i.job_id, 'number', i.number, 'name', i.name, 'kind', i.kind,
      'status', private.invoice_state(i.status, i.amount_cents, p.paid, i.due_on),
      'amountCents', i.amount_cents, 'paidCents', p.paid, 'balanceCents', i.amount_cents - p.paid,
      'issuedOn', i.issued_on, 'dueOn', i.due_on, 'sentAt', i.sent_at,
      'customerName', c.name, 'jobName', j.name) order by i.issued_on desc, i.number desc)
    from public.invoices i
    join public.jobs j on j.id = i.job_id
    left join public.contacts c on c.id = j.contact_id
    cross join lateral (
      select coalesce(sum(amount_cents), 0)::bigint as paid
      from public.invoice_payments where invoice_id = i.id) p
    where i.org_id = company and (requested_job is null or i.job_id = requested_job)
  ), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_job_costing()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see job costing.' using errcode = '42501';
  end if;
  return coalesce((
    with work as (
      select (w ->> 'projectId')::uuid as job_id, (w ->> 'hours')::numeric as hours,
        (w ->> 'wages')::numeric as wages, (w ->> 'unpricedHours')::numeric as unpriced
      from jsonb_array_elements(public.get_job_work_summary(now()) -> 'rows') w
    )
    select jsonb_agg(jsonb_build_object(
      'id', j.id, 'name', j.name, 'status', j.status, 'stageName', s.name,
      'startedOn', j.started_on, 'completedOn', j.completed_on,
      'revenueCents', j.contract_amount_cents,
      'invoicedCents', coalesce(inv.invoiced, 0), 'paidCents', coalesce(inv.paid, 0),
      'hours', round(coalesce(w.hours, 0), 2), 'labourCents', round(coalesce(w.wages, 0) * 100),
      'unpricedHours', round(coalesce(w.unpriced, 0), 2))
      order by coalesce(j.completed_on, j.started_on, j.created_at::date) desc)
    from public.jobs j
    left join work w on w.job_id = j.id
    left join public.pipeline_stages s on s.id = private.current_pipeline_stage(j.id)
    left join lateral (
      select sum(i.amount_cents) as invoiced,
        sum((select coalesce(sum(p.amount_cents), 0) from public.invoice_payments p where p.invoice_id = i.id)) as paid
      from public.invoices i where i.job_id = j.id and i.status <> 'void'
    ) inv on true
    where j.org_id = company and j.archived_at is null and j.is_feed_visible is not false
      and j.status in ('scheduled', 'active', 'completed')
  ), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_job_schedule(range_start date, range_end date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see the schedule.' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'jobs', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', j.id, 'name', j.name, 'address', coalesce(j.formatted_address, j.address_line_1),
        'startOn', j.scheduled_on, 'endOn', coalesce(j.scheduled_end_on, j.scheduled_on),
        'startTime', left(j.scheduled_start_time::text, 5), 'endTime', left(j.scheduled_end_time::text, 5),
        'status', j.status, 'valueCents', j.contract_amount_cents,
        'stageName', s.name,
        'crewId', c.id, 'crewName', c.name, 'crewColor', c.color,
        'crew', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'name', e.full_name)
            order by (e.id = c.lead_employee_id) desc, e.full_name)
          from public.job_assignments a join public.employees e on e.id = a.employee_id
          where a.job_id = j.id and a.status = 'active'), '[]'::jsonb))
        order by j.scheduled_on, j.scheduled_start_time nulls first, j.name)
      from public.jobs j
      left join public.pipeline_stages s on s.id = private.current_pipeline_stage(j.id)
      left join public.job_crews jc on jc.job_id = j.id
      left join public.crews c on c.id = jc.crew_id
      where j.org_id = company and j.archived_at is null and j.is_feed_visible is not false
        and j.status in ('scheduled', 'active', 'completed')
        and j.scheduled_on <= range_end and coalesce(j.scheduled_end_on, j.scheduled_on) >= range_start
    ), '[]'::jsonb),
    'pending', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', j.id, 'name', j.name, 'proposalName', q.name, 'valueCents', j.contract_amount_cents,
        'acceptedAt', coalesce(q.accepted_at, j.created_at), 'crewId', jc.crew_id)
        order by coalesce(q.accepted_at, j.created_at) desc)
      from public.jobs j
      left join public.quotes q on q.id = j.accepted_quote_id
      left join public.job_crews jc on jc.job_id = j.id
      where j.org_id = company and j.archived_at is null and j.is_feed_visible is not false
        and j.status = 'scheduled' and j.scheduled_on is null
    ), '[]'::jsonb),
    'crew', coalesce((
      select jsonb_agg(jsonb_build_object('id', e.id, 'name', coalesce(e.full_name, e.email)) order by e.full_name)
      from public.org_members m join public.employees e on e.id = m.user_id
      where m.org_id = company and m.is_active
    ), '[]'::jsonb),
    'crews', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'color', c.color) order by lower(c.name))
      from public.crews c where c.org_id = company
    ), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_job_work_summary(calculated_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with priced as (
 select t.job_id,t.job_name,t.started_at,t.id,
 (greatest(0,extract(epoch from(date_trunc('milliseconds',case when t.status='active' then calculated_at else coalesce(t.ended_at,calculated_at) end)-date_trunc('milliseconds',t.started_at)))/3600))::double precision as hours,
 r.hourly_rate_cents::double precision/100 as rate
 from public.time_entries t left join lateral (
  select hourly_rate_cents from public.employee_pay_rates r where r.employee_id=t.employee_id and r.effective_from <= (t.started_at at time zone 'UTC')::date order by r.effective_from desc limit 1
 ) r on true where t.job_id is not null
), work as (
 select job_id,sum(hours) as hours,coalesce(sum(hours*rate),0) as wages,coalesce(sum(hours) filter(where rate is null),0) as unpriced,max(started_at) as last_clock,
 (array_agg(job_name order by started_at desc,id))[1] as name from priced group by job_id
), assignments as(select job_id,count(*) as assigned from public.job_assignments where status='active' group by job_id)
select jsonb_build_object('calculatedAt',calculated_at,'rows',coalesce((select jsonb_agg(jsonb_build_object(
 'projectId',coalesce(w.job_id,a.job_id),'hours',coalesce(w.hours,0),'wages',coalesce(w.wages,0),'unpricedHours',coalesce(w.unpriced,0),
 'lastClockIn',w.last_clock,'name',w.name,'assignedCount',coalesce(a.assigned,0))) from work w full join assignments a on a.job_id=w.job_id),'[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_labour_budget_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
  current_settings record;
begin
  if not private.is_org_member(company) then
    raise exception 'You do not have access to this company.' using errcode = '42501';
  end if;
  select * into current_settings from private.labour_budget_settings(company);
  return jsonb_build_object(
    'hourly_rate_cents', current_settings.planning_hourly_rate_cents,
    'crew_hours_percent', current_settings.allocation_percent,
    'cost_target_percent', current_settings.cost_target_percent,
    'can_edit', coalesce(private.org_role(company) in ('owner', 'admin'), false));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_labour_budgets_page(search_text text DEFAULT ''::text, page_number integer DEFAULT 1, calculated_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with work as materialized (
 select * from jsonb_to_recordset(public.get_job_work_summary(calculated_at)->'rows') as w("projectId" uuid,hours double precision,wages double precision,"unpricedHours" double precision,"lastClockIn" timestamptz,name text,"assignedCount" bigint)
), visible as (
 select j.* from public.jobs j where j.is_feed_visible and not (
 coalesce(j.source,'')='legacy_companycam' and coalesce(j.contract_amount_cents,0)=0 and j.accepted_quote_id is null
 and exists(select 1 from jsonb_array_elements(case when jsonb_typeof(j.metadata->'labels')='array' then j.metadata->'labels' else '[]'::jsonb end) l where lower(btrim(coalesce(l->>'display_value',l->>'value',''))) in ('lead','proposal sent'))
 )
), base as materialized (
 select j.id,case when v.id is not null then v.name else w.name end as name,
 case when v.id is not null then coalesce(v.formatted_address,v.address_line_1) end as address,
 v.started_on,v.production_month,b.closed_at,
 b.budget_minutes::double precision/60 as budget_hours,b.hourly_rate_cents::double precision/100 as hourly_rate,
 case when b.amount_including_tax_cents>0 then b.amount_including_tax_cents::double precision/100 when j.contract_amount_cents>0 then j.contract_amount_cents::double precision/100 end as amount,
 coalesce(w.hours,0) as hours,coalesce(w.wages,0) as wages,coalesce(w."unpricedHours",0) as unpriced,w."lastClockIn" as last_clock,coalesce(w."assignedCount",0) as assigned
 from public.jobs j left join visible v on v.id=j.id left join work w on w."projectId"=j.id
 left join lateral(select * from public.job_budgets b where b.job_id=j.id and b.source in ('manual','project_budget') and b.status in ('active','closed') order by b.updated_at desc,(b.source='manual') desc,b.version desc limit 1)b on true
 where (v.id is not null or w.name is not null)
), filtered as materialized (
 select * from base where nullif(btrim(name),'') is not null and strpos(lower(btrim(name)),lower(coalesce(search_text,'')))>0
), totals as (
 select count(*) as total,
 count(*) filter(where amount>0 and wages>0 and wages/amount*100>=40) as over_count,
 count(*) filter(where amount>0 and wages>0 and closed_at is null and last_clock<=calculated_at-interval '720 hours') as ready_count from filtered
), page as (
 select * from filtered order by (closed_at is null and last_clock is not null) desc,
 case when closed_at is null then last_clock end desc nulls last,coalesce(started_on,'1970-01-01'::date) desc,btrim(name) collate "en-CA-x-icu",id
 limit 50 offset (least(greatest(coalesce(page_number,1),1),greatest(1,(select ceil(total/50.0)::integer from totals)))-1)*50
)
select jsonb_build_object('total',t.total,'calculatedAt',calculated_at,'totals',jsonb_build_object('overCount',t.over_count,'readyToCloseCount',t.ready_count),
'rows',coalesce((select jsonb_agg(jsonb_build_object(
 'projectId',p.id,'name',btrim(p.name),'address',p.address,'startedOn',p.started_on,'productionMonth',p.production_month,
 'budgetedHours',p.budget_hours,'hourlyRate',p.hourly_rate,'amount',p.amount,'closedAt',p.closed_at,
 'hours',p.hours,'wages',p.wages,'unpricedHours',p.unpriced,'lastClockIn',p.last_clock,'assignedCount',p.assigned)) from page p),'[]'::jsonb)) from totals t;
$function$;

CREATE OR REPLACE FUNCTION public.get_lead_intake_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  current_token text;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see lead intake.' using errcode = '42501';
  end if;
  insert into private.lead_intake_tokens (org_id, token, created_by)
  values (company, private.new_lead_intake_token(), auth.uid())
  on conflict (org_id) do nothing;
  select token into current_token from private.lead_intake_tokens where org_id = company;
  return jsonb_build_object(
    'token', current_token,
    'deliveries', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', d.id, 'source', d.source, 'status', d.status, 'summary', d.summary,
        'error', d.error, 'leadId', l.id, 'receivedAt', d.received_at) order by d.received_at desc)
      from (
        select * from private.lead_intake_deliveries
        where org_id = company order by received_at desc limit 20
      ) d
      left join public.leads l on l.id = d.lead_id
    ), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_message_preferences(requested_message uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object(
    'company', o.name,
    'channel', m.channel,
    'email', case when nullif(btrim(c.email), '') is not null or m.channel = 'email'
      then private.preference_choice(c.id, 'email') end,
    'sms', case when nullif(btrim(c.phone), '') is not null or m.channel = 'sms'
      then private.preference_choice(c.id, 'sms') end)
  from public.outbound_messages m
  join public.contacts c on c.id = m.contact_id
  join public.organizations o on o.id = m.org_id
  where m.id = requested_message and m.to_override is null
$function$;

CREATE OR REPLACE FUNCTION public.get_messaging_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  settings private.org_messaging%rowtype;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see messaging settings.' using errcode = '42501';
  end if;
  select * into settings from private.org_messaging where org_id = company;
  return jsonb_build_object(
    'quoConnected', settings.quo_api_key is not null and settings.quo_from_number is not null,
    'quoFromNumber', settings.quo_from_number,
    'quoLineName', settings.quo_line_name,
    'quoSync', case when settings.quo_api_key is not null then jsonb_build_object(
      'status', settings.quo_sync_status,
      'conversations', settings.quo_synced_conversations,
      'texts', (select count(*) from public.conversation_messages
        where org_id = company and channel = 'sms'),
      'calls', (select count(*) from public.conversation_messages
        where org_id = company and channel = 'call'),
      'startedAt', settings.quo_sync_started_at,
      'finishedAt', settings.quo_sync_finished_at,
      'error', settings.quo_sync_error) end,
    'lastTextReceivedAt', settings.last_text_received_at,
    'lastEmailReceivedAt', settings.last_email_received_at,
    'replyToEmail', settings.reply_to_email);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_my_calendar_connection()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((
    select jsonb_build_object('connected', true, 'googleEmail', c.google_email, 'status', c.status,
      'syncAppointments', c.sync_appointments, 'syncJobs', c.sync_jobs,
      'blocksEveryone', c.blocks_everyone, 'lastError', c.last_error,
      'pending', (select count(*) from private.calendar_sync_queue q where q.user_id = c.user_id))
    from private.calendar_connections c where c.user_id = auth.uid()),
    jsonb_build_object('connected', false))
$function$;

CREATE OR REPLACE FUNCTION public.get_my_notifications(requested_limit integer DEFAULT 30, requested_before timestamp with time zone DEFAULT NULL::timestamp with time zone, requested_unread_only boolean DEFAULT false, requested_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', n.id, 'kind', n.kind, 'title', n.title, 'body', n.body, 'link', n.link,
      'recordId', n.record_id, 'createdAt', n.created_at, 'readAt', n.read_at)
    order by n.created_at desc, n.id desc), '[]'::jsonb)
  from (
    select * from public.notifications
    where user_id = auth.uid()
      and (requested_before is null or created_at < requested_before
        or (created_at = requested_before and id < requested_before_id))
      and (not coalesce(requested_unread_only, false) or read_at is null)
    order by created_at desc, id desc
    limit least(greatest(coalesce(requested_limit, 30), 1), 100)
  ) n
$function$;

CREATE OR REPLACE FUNCTION public.get_my_unread_notification_count()
 RETURNS integer
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select count(*)::integer from public.notifications where user_id = auth.uid() and read_at is null
$function$;

CREATE OR REPLACE FUNCTION public.get_new_lead_ids()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select l.id
  from public.leads l
  where l.org_id = private.home_org_id()
    and not exists (select 1 from public.lead_openings o where o.lead_id = l.id);
$function$;

CREATE OR REPLACE FUNCTION public.get_outbound_activity(requested_status text DEFAULT 'all'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see messages.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
        'id', m.id, 'channel', m.channel, 'kind', private.message_kind(m), 'status', m.status,
        'error', m.error, 'subject', private.fill_placeholders(m.subject, c.name, o.name, o.phone),
        'preview', left(btrim(regexp_replace(private.fill_placeholders(m.body, c.name, o.name, o.phone), '\s+', ' ', 'g')), 200),
        'scheduledFor', m.scheduled_for, 'sentAt', m.sent_at, 'deliveredAt', m.delivered_at,
        'customerName', nullif(btrim(c.name), ''), 'contactId', m.contact_id, 'recordId', m.record_id,
        'conversationId', coalesce(m.conversation_id, v.id),
        'to', coalesce(m.to_override, nullif(btrim(case m.channel when 'email' then c.email else c.phone end), '')),
        'isTest', m.to_override is not null and m.conversation_id is null)
      order by case when requested_status = 'queued' then m.scheduled_for end,
        coalesce(m.sent_at, m.scheduled_for) desc)
    from (
      select * from public.outbound_messages q
      where q.org_id = company
        and case requested_status
          when 'queued' then q.status in ('queued', 'sending')
          when 'sent' then q.status = 'sent'
          when 'failed' then q.status = 'failed'
          when 'skipped' then q.status in ('skipped', 'cancelled')
          else q.status <> 'cancelled' and (q.status not in ('queued', 'sending') or q.scheduled_for <= now()) end
      order by case when requested_status = 'queued' then q.scheduled_for end,
        coalesce(q.sent_at, q.scheduled_for) desc
      limit 300
    ) m
    join public.organizations o on o.id = m.org_id
    left join public.contacts c on c.id = m.contact_id
    left join public.conversations v on v.org_id = m.org_id and v.contact_id = m.contact_id
      and v.last_message_at is not null and m.to_override is null
  ), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_overview_movement(calculated_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
select coalesce(jsonb_agg(to_jsonb(t) order by (status='active') desc,coalesce(ended_at,started_at) desc,id),'[]'::jsonb) from(
 select id,employee_id as user_id,employee_name as user_name,employee_email as user_email,job_id as companycam_project_id,job_name as project_name,job_address as project_address,client_entry_id,started_at,ended_at,case when status='completed' then 'complete' else status end status,clock_in_latitude,clock_in_longitude,last_distance_meters,is_on_site
 from public.time_entries where (started_at>=calculated_at-interval '720 hours' or status='active') and (status='active' or (started_at at time zone 'America/Toronto')::date=(calculated_at at time zone 'America/Toronto')::date or (ended_at at time zone 'America/Toronto')::date=(calculated_at at time zone 'America/Toronto')::date)
)t;
$function$;

CREATE OR REPLACE FUNCTION public.get_overview_summary(calculated_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with entries as materialized (
 select t.*,d.total_ms,d.on_site_ms,d.off_site_ms,(t.started_at at time zone 'America/Toronto')::date as day
 from public.time_entries t cross join lateral public.admin_entry_durations(t.started_at,t.ended_at,t.status,t.segments,t.is_on_site,calculated_at)d
 where t.started_at>=calculated_at-interval '720 hours' or t.status='active'
), compact as materialized(
 select id,employee_id as user_id,employee_name as user_name,job_name as project_name,started_at,ended_at,case when status='completed' then 'complete' else status end as status,last_distance_meters,day from entries
), activity_days as(select distinct day from entries order by day desc limit 7),
crew as(select e.id,coalesce(e.full_name,e.email,'Unknown') name,coalesce(sum(t.total_ms)/3600000,0) hours from public.employees e left join entries t on t.employee_id=e.id group by e.id,e.full_name,e.email),
project_work as(select job_id,sum(total_ms)/3600000 hours,max(started_at) last_activity,(array_agg(job_name order by started_at desc,id))[1] entry_name from entries where job_id is not null group by job_id),
project_names as(select w.*,case when j.is_feed_visible and not(coalesce(j.source,'')='legacy_companycam' and coalesce(j.contract_amount_cents,0)=0 and j.accepted_quote_id is null and exists(select 1 from jsonb_array_elements(case when jsonb_typeof(j.metadata->'labels')='array' then j.metadata->'labels' else '[]'::jsonb end)l where lower(btrim(coalesce(l->>'display_value',l->>'value',''))) in('lead','proposal sent'))) then j.name else w.entry_name end name from project_work w left join public.jobs j on j.id=w.job_id),
days as(select ((calculated_at-i*interval '24 hours') at time zone 'America/Toronto')::date as day from generate_series(0,13)i),
daily as(select d.day,coalesce(sum(e.on_site_ms)/3600000,0) onsite,coalesce(sum(e.off_site_ms)/3600000,0) offsite from days d left join entries e on e.day=d.day group by d.day)
select jsonb_build_object('calculatedAt',calculated_at,
 'hoursThisWeek',coalesce((select sum(total_ms)/3600000 from entries where started_at>=calculated_at-interval '168 hours' and started_at<calculated_at+interval '24 hours'),0),
 'hoursLastWeek',coalesce((select sum(total_ms)/3600000 from entries where started_at>=calculated_at-interval '336 hours' and started_at<calculated_at-interval '168 hours'),0),
 'activeCount',(select count(*) from entries where status='active'),'employeeCount',(select count(*) from public.employees),'activeEmployees',(select count(*) from public.employees where is_active),
 'onSitePct',coalesce((select floor(sum(on_site_ms)/nullif(sum(total_ms),0)*100+0.5) from entries),0),
 'dayData',(select jsonb_agg(jsonb_build_object('day',day,'onSite',floor(onsite*10+0.5)/10,'offSite',floor(offsite*10+0.5)/10,'total',floor((onsite+offsite)*10+0.5)/10) order by day) from daily),
 'topEmployees',coalesce((select jsonb_agg(jsonb_build_object('name',name,'hours',floor(hours*10+0.5)/10)) from(select * from crew where hours>0 order by hours desc,name collate "en-CA-x-icu",id limit 8)p),'[]'::jsonb),
 'topProjects',coalesce((select jsonb_agg(jsonb_build_object('name',btrim(name),'hours',floor(hours*10+0.5)/10)) from(select * from project_names where hours>0 and nullif(btrim(name),'') is not null order by last_activity desc,hours desc,name collate "en-CA-x-icu",job_id limit 8)p),'[]'::jsonb),
 'activeEntries',coalesce((select jsonb_agg(to_jsonb(c)-'day' order by started_at desc,id) from compact c where status='active'),'[]'::jsonb),
 'activityEntries',coalesce((select jsonb_agg(to_jsonb(c)-'day' order by started_at desc,id) from compact c where day in(select day from activity_days)),'[]'::jsonb),
 'offsiteEntries',coalesce((select jsonb_agg(to_jsonb(c)-'day') from(select * from compact where last_distance_meters>250 order by started_at desc,id limit 6)c),'[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_payment_settings(requested_org uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce(requested_org, private.home_org_id());
  settings private.org_stripe%rowtype;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see payment settings.' using errcode = '42501';
  end if;
  select * into settings from private.org_stripe where org_id = company;
  return jsonb_build_object(
    'orgId', company,
    'canEdit', coalesce(private.org_role(company) in ('owner', 'admin'), false),
    'keyConnected', settings.secret_key is not null,
    'keyEnding', right(settings.secret_key, 4),
    'testMode', coalesce(settings.secret_key like '%\_test\_%', false),
    'webhookConnected', settings.webhook_secret is not null,
    'webhookEnding', right(settings.webhook_secret, 4),
    'acceptCards', coalesce(settings.accept_cards, false),
    'cardFeePercent', coalesce(settings.card_fee_percent, 0));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_photo_annotations(requested_project_id uuid, requested_media_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select jsonb_build_object('revision',source_metadata->>'annotation_revision',
    'document',coalesce(source_metadata->'annotations','{"version":1,"shapes":[]}'::jsonb))
  from public.job_media where id=requested_media_id and media_type='image'
    and (job_id=requested_project_id or lead_id=requested_project_id)
    and source_metadata->>'photo_trashed_at' is null;
$function$;

CREATE OR REPLACE FUNCTION public.get_photo_feed_page(project_filter uuid DEFAULT NULL::uuid, creator_filter text DEFAULT NULL::text, media_filter text DEFAULT NULL::text, since_filter timestamp with time zone DEFAULT NULL::timestamp with time zone, after_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
 SET plan_cache_mode TO 'force_custom_plan'
AS $function$
begin
return (with batch as materialized (
 select * from public.admin_photo_feed p
 where (project_filter is null or p.owner_id=project_filter) and (creator_filter is null or p.creator_name=creator_filter)
 and (media_filter is null or p.media_type=media_filter) and (since_filter is null or p.display_at>=since_filter)
 and (after_cursor is null or
  (coalesce(p.captured_at,'-infinity'::timestamptz),p.created_at,p.id) <
  (coalesce((after_cursor->>'capturedAt')::timestamptz,'-infinity'::timestamptz),(after_cursor->>'createdAt')::timestamptz,(after_cursor->>'id')::uuid))
 order by p.captured_at desc nulls last,p.created_at desc,p.id desc limit 61
), page as materialized(select * from batch order by captured_at desc nulls last,created_at desc,id desc limit 60)
select jsonb_build_object('items',coalesce((select jsonb_agg(jsonb_build_object(
 'id',id,'ownerProjectId',owner_id,'ownerKind',owner_kind,'projectName',project_name,'address',address,'mediaType',media_type,'mimeType',mime_type,'durationMs',duration_ms,'capturedAt',display_at,'creatorName',creator_name,'description',description
 ) order by captured_at desc nulls last,created_at desc,id desc) from page),'[]'::jsonb),
 'nextCursor',case when (select count(*) from batch)>60 then (select jsonb_build_object('capturedAt',captured_at,'createdAt',created_at,'id',id) from page order by captured_at asc nulls first,created_at asc,id asc limit 1) end));
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_photo_feed_summary(project_filter uuid DEFAULT NULL::uuid, creator_filter text DEFAULT NULL::text, media_filter text DEFAULT NULL::text, since_filter timestamp with time zone DEFAULT NULL::timestamp with time zone, include_options boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
 SET plan_cache_mode TO 'force_custom_plan'
AS $function$
begin
return (select jsonb_build_object('total',(select count(*) from public.admin_photo_feed p where (project_filter is null or p.owner_id=project_filter) and (creator_filter is null or p.creator_name=creator_filter) and (media_filter is null or p.media_type=media_filter) and (since_filter is null or p.display_at>=since_filter)),
'projects',case when include_options then coalesce((select jsonb_agg(jsonb_build_array(owner_id,project_name) order by project_name collate "en-CA-x-icu",owner_id) from (select distinct owner_id,project_name from public.admin_photo_feed)p),'[]'::jsonb) end,
'creators',case when include_options then coalesce((select jsonb_agg(jsonb_build_array(creator_name,n) order by creator_name collate "en-CA-x-icu") from(select creator_name,count(*) n from public.admin_photo_feed group by creator_name)p),'[]'::jsonb) end));
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_photo_trash(requested_project_id uuid DEFAULT NULL::uuid, requested_media_id uuid DEFAULT NULL::uuid)
 RETURNS SETOF job_media
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select * from private.get_photo_trash(requested_project_id,requested_media_id);
$function$;

CREATE OR REPLACE FUNCTION public.get_pipeline_board(requested_pipeline text, include_closed boolean DEFAULT false, archived_cards boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  result jsonb;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can open the pipeline.' using errcode = '42501';
  end if;
  if requested_pipeline not in ('sales', 'jobs') then
    raise exception 'Unknown pipeline.' using errcode = '22023';
  end if;

  with records as (
    select l.id, l.id as lead_id, greatest(l.updated_at, pp.moved_at) as updated_at, l.created_at,
      l.source, l.address,
      coalesce(nullif(btrim(c.name), ''), 'Unnamed lead') as name,
      l.estimate_appointment_on as date_on,
      q.id as quote_id, q.status as quote_status, q.amount_cents as value_cents,
      q.sent_at as quote_sent_at, q.viewed_at as quote_viewed_at,
      pp.stage_id as placed_stage_id, pp.moved_at as placed_at,
      case when l.status = 'cancelled'
        then coalesce(pp.stage_id, private.archived_deal_stage(l.org_id, l.pipeline_stage_raw))
        else private.current_pipeline_stage(l.id) end as stage_id,
      l.status = 'cancelled' as archived, l.contact_id
    from public.leads l
    left join public.contacts c on c.id = l.contact_id
    left join public.pipeline_placements pp on pp.record_id = l.id
    left join lateral (
      select q.id, q.status, q.amount_cents, q.sent_at, q.viewed_at from public.quotes q
      where q.lead_id = l.id and q.status <> 'superseded'
      order by (q.status in ('sent', 'accepted')) desc, q.updated_at desc
      limit 1
    ) q on true
    where requested_pipeline = 'sales' and l.org_id = company
      and l.status <> 'won'
    union all
    select j.id, j.lead_id, greatest(j.updated_at, pp.moved_at), j.created_at, l.source,
      coalesce(j.formatted_address, j.address_line_1),
      j.name, j.scheduled_on, j.accepted_quote_id, null, j.contract_amount_cents,
      null, null,
      pp.stage_id, pp.moved_at,
      case when j.archived_at is null and j.status <> 'archived' then private.current_pipeline_stage(j.id)
        else coalesce(pp.stage_id, private.derived_pipeline_stage(j.org_id, 'jobs',
          case when j.status in ('scheduled', 'active') then j.status else 'completed' end, null, true)) end,
      j.archived_at is not null or j.status = 'archived', j.contact_id
    from public.jobs j
    left join public.leads l on l.id = j.lead_id
    left join public.pipeline_placements pp on pp.record_id = j.id
    where requested_pipeline = 'jobs' and j.org_id = company
      and j.status in ('scheduled', 'active', 'completed', 'archived')
      and j.is_feed_visible is not false
  ), stages as (
    select s.*,
      (select count(*) from records r where r.stage_id = s.id and not r.archived) as card_count,
      (select count(*) from records r where r.stage_id = s.id and r.archived) as archived_count,
      (select coalesce(sum(r.value_cents), 0) from records r where r.stage_id = s.id and not r.archived) as value_cents
    from public.pipeline_stages s
    where s.org_id = company and s.pipeline = requested_pipeline
  )
  select jsonb_build_object(
    'pipeline', requested_pipeline,
    'stages', coalesce((select jsonb_agg(jsonb_build_object(
        'id', s.id, 'name', s.name, 'position', s.position, 'isClosed', s.is_closed,
        'recordStatus', s.record_status, 'dripsEnabled', s.drips_enabled,
        'count', s.card_count, 'archivedCount', s.archived_count, 'valueCents', s.value_cents) order by s.position)
      from stages s), '[]'::jsonb),
    'cards', coalesce((select jsonb_agg(jsonb_build_object(
        'id', r.id, 'stageId', r.stage_id, 'name', r.name, 'source', r.source,
        'address', r.address, 'dateOn', r.date_on, 'valueCents', r.value_cents,
        'quoteId', r.quote_id, 'quoteStatus', r.quote_status, 'updatedAt', r.updated_at,
        'createdAt', r.created_at,
        'stageEnteredAt', case when r.placed_stage_id = r.stage_id then r.placed_at else r.created_at end,
        'lastTouchAt', (
          select max(t.at) from (
            select max(m.sent_at) as at from public.outbound_messages m
            where m.record_id in (r.id, r.lead_id) and m.status = 'sent'
            union all
            select max(n.created_at) from public.project_notes n
            where n.project_id in (r.id, r.lead_id)
          ) t),
        'quoteSentAt', r.quote_sent_at, 'quoteViewedAt', r.quote_viewed_at,
        'salespersonId', ds.salesperson_id, 'salespersonName', e.full_name,
        'projectManagerId', ds.project_manager_id,
        'contactId', r.contact_id, 'dripsPaused', coalesce(ds.drips_paused, false),
        'archived', r.archived,
        'labels', coalesce((select jsonb_agg(jsonb_build_object(
            'id', pl.id, 'name', pl.name, 'color', pl.color) order by pl.name)
          from public.project_label_links ll
          join public.project_labels pl on pl.id = ll.label_id
          where ll.project_id = r.id), '[]'::jsonb))
        order by r.updated_at desc, r.id)
      from records r
      join stages s on s.id = r.stage_id
      left join public.deal_settings ds on ds.record_id = r.id
      left join public.employees e on e.id = ds.salesperson_id
      where (include_closed or not s.is_closed) and r.archived = archived_cards), '[]'::jsonb)
  ) into result;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION public.get_public_payment_options(requested_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target public.invoices%rowtype;
  fee_percent numeric;
begin
  if requested_token is null or char_length(requested_token) < 12 then
    return null;
  end if;
  select * into target from private.payable_invoice(requested_token);
  if target.id is null then
    return null;
  end if;
  select s.card_fee_percent into fee_percent from private.org_stripe s
  where s.org_id = target.org_id and s.accept_cards;
  if not found then
    return null;
  end if;
  return private.payment_offer(target, fee_percent);
end
$function$;

CREATE OR REPLACE FUNCTION public.get_quo_webhook(requested_token text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select jsonb_build_object('orgId', org_id, 'number', quo_from_number,
    'secrets', to_jsonb(array_remove(array[quo_webhook_secret, quo_call_webhook_secret], null)))
  from private.org_messaging
  where quo_webhook_token = requested_token and length(requested_token) >= 24
$function$;

CREATE OR REPLACE FUNCTION public.get_report(requested_kind text, range_start date, range_end date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  zone text;
  from_ts timestamptz;
  to_ts timestamptz;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can run reports.' using errcode = '42501';
  end if;
  select timezone into zone from public.organizations where id = company;
  from_ts := range_start::timestamp at time zone zone;
  to_ts := (range_end + 1)::timestamp at time zone zone;

  if requested_kind = 'leads' then
    return coalesce((select jsonb_agg(jsonb_build_object(
        'Date', to_char(l.created_at at time zone zone, 'YYYY-MM-DD'), 'Customer', c.name, 'Email', c.email,
        'Phone', c.phone, 'Source', l.source, 'Status', l.status, 'Stage', s.name) order by l.created_at desc)
      from public.leads l
      left join public.contacts c on c.id = l.contact_id
      left join public.pipeline_stages s on s.id = private.current_pipeline_stage(l.id)
      where l.org_id = company and l.created_at >= from_ts and l.created_at < to_ts), '[]'::jsonb);
  elsif requested_kind = 'closed_deals' then
    return coalesce((select jsonb_agg(jsonb_build_object(
        'Date', to_char(coalesce(q.signed_at, q.accepted_at) at time zone zone, 'YYYY-MM-DD'), 'Customer', c.name,
        'Proposal', q.name, 'Amount', round(q.amount_cents / 100.0, 2), 'Source', l.source)
        order by coalesce(q.signed_at, q.accepted_at) desc)
      from public.quotes q
      join public.leads l on l.id = q.lead_id
      left join public.contacts c on c.id = l.contact_id
      where q.org_id = company and q.status = 'accepted'
        and coalesce(q.signed_at, q.accepted_at) >= from_ts and coalesce(q.signed_at, q.accepted_at) < to_ts), '[]'::jsonb);
  elsif requested_kind = 'sales' then
    return coalesce((select jsonb_agg(row_data order by (row_data ->> 'Sales')::numeric desc)
      from (
        select jsonb_build_object('Source', coalesce(nullif(btrim(l.source), ''), 'No source'),
          'Jobs won', count(*), 'Sales', round(sum(q.amount_cents) / 100.0, 2),
          'Average job', round(avg(q.amount_cents) / 100.0, 2)) as row_data
        from public.quotes q join public.leads l on l.id = q.lead_id
        where q.org_id = company and q.status = 'accepted'
          and coalesce(q.signed_at, q.accepted_at) >= from_ts and coalesce(q.signed_at, q.accepted_at) < to_ts
        group by coalesce(nullif(btrim(l.source), ''), 'No source')) grouped), '[]'::jsonb);
  elsif requested_kind = 'production' then
    return coalesce((select jsonb_agg(jsonb_build_object(
        'Completed', j.completed_on, 'Job', j.name, 'Started', j.started_on,
        'Amount', round(j.contract_amount_cents / 100.0, 2)) order by j.completed_on desc)
      from public.jobs j
      where j.org_id = company and j.status = 'completed'
        and j.completed_on between range_start and range_end), '[]'::jsonb);
  elsif requested_kind = 'proposals_sent' then
    return coalesce((select jsonb_agg(jsonb_build_object(
        'Sent', to_char(coalesce(q.sent_at, q.created_at) at time zone zone, 'YYYY-MM-DD'), 'Customer', c.name,
        'Proposal', q.name, 'Status', q.status, 'Amount', round(q.amount_cents / 100.0, 2))
        order by coalesce(q.sent_at, q.created_at) desc)
      from public.quotes q
      join public.leads l on l.id = q.lead_id
      left join public.contacts c on c.id = l.contact_id
      where q.org_id = company and q.status in ('sent', 'accepted', 'declined', 'expired')
        and coalesce(q.sent_at, q.created_at) >= from_ts and coalesce(q.sent_at, q.created_at) < to_ts), '[]'::jsonb);
  end if;
  raise exception 'Unknown report.' using errcode = '22023';
end
$function$;

CREATE OR REPLACE FUNCTION public.get_review_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  reviews jsonb;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see review settings.' using errcode = '42501';
  end if;
  select coalesce(settings -> 'reviews', '{}'::jsonb) into reviews from public.organizations where id = company;
  return jsonb_build_object(
    'reviewLink', nullif(reviews ->> 'link', ''),
    'reviewDelayDays', coalesce((reviews ->> 'request_delay_days')::integer, 3),
    'aftercareDelayDays', coalesce((reviews ->> 'aftercare_delay_days')::integer, 30));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_sales_metrics(range_start date, range_end date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  zone text;
  from_ts timestamptz;
  to_ts timestamptz;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see metrics.' using errcode = '42501';
  end if;
  select timezone into zone from public.organizations where id = company;
  from_ts := range_start::timestamp at time zone zone;
  to_ts := (range_end + 1)::timestamp at time zone zone;

  return (
    with won as (
      select q.amount_cents, l.source
      from public.quotes q join public.leads l on l.id = q.lead_id
      where q.org_id = company and q.status = 'accepted'
        and coalesce(q.signed_at, q.accepted_at) >= from_ts and coalesce(q.signed_at, q.accepted_at) < to_ts
    ), sent as (
      select count(*) as n from public.quotes q
      where q.org_id = company and q.status in ('sent', 'accepted', 'declined', 'expired')
        and coalesce(q.sent_at, q.created_at) >= from_ts and coalesce(q.sent_at, q.created_at) < to_ts
    ), new_leads as (
      select l.id, l.source,
        l.status in ('estimate_scheduled', 'estimated', 'proposal_sent', 'won')
          or l.estimate_appointment_on is not null
          or exists (select 1 from public.appointments a where a.project_id = l.id) as booked
      from public.leads l
      where l.org_id = company and l.created_at >= from_ts and l.created_at < to_ts
    )
    select jsonb_build_object(
      'salesCents', (select coalesce(sum(amount_cents), 0) from won),
      'jobsWon', (select count(*) from won),
      'proposalsSent', (select n from sent),
      'leads', (select count(*) from new_leads),
      'booked', (select count(*) from new_leads where booked),
      'appointments', (select count(*) from public.appointments a
        where a.org_id = company and a.status <> 'cancelled' and a.starts_at >= from_ts and a.starts_at < to_ts),
      'bySource', coalesce((
        select jsonb_agg(jsonb_build_object('source', src, 'leads', leads, 'booked', booked, 'jobsWon', jobs_won,
          'salesCents', sales) order by sales desc, leads desc)
        from (
          select src, sum(leads) as leads, sum(booked) as booked, sum(jobs_won) as jobs_won, sum(sales) as sales
          from (
            select coalesce(nullif(btrim(source), ''), 'No source'), count(*),
              count(*) filter (where booked), 0::bigint, 0::bigint
            from new_leads group by 1
            union all
            select coalesce(nullif(btrim(source), ''), 'No source'), 0, 0, count(*), sum(amount_cents)
            from won group by 1
          ) parts(src, leads, booked, jobs_won, sales)
          group by src
        ) totals
      ), '[]'::jsonb)
    ));
end
$function$;

CREATE OR REPLACE FUNCTION public.get_timesheet_options()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
select jsonb_build_object('employees',coalesce((select jsonb_agg(jsonb_build_object('user_id',id,'full_name',full_name,'email',email) order by full_name nulls last,id) from public.employees),'[]'::jsonb),
'projects',coalesce((select jsonb_agg(jsonb_build_object('companycam_id',j.id,'name',j.name) order by j.updated_at desc,j.id) from public.jobs j where j.is_feed_visible and not(coalesce(j.source,'')='legacy_companycam' and coalesce(j.contract_amount_cents,0)=0 and j.accepted_quote_id is null and exists(select 1 from jsonb_array_elements(case when jsonb_typeof(j.metadata->'labels')='array' then j.metadata->'labels' else '[]'::jsonb end)l where lower(btrim(coalesce(l->>'display_value',l->>'value',''))) in('lead','proposal sent')))),'[]'::jsonb));
$function$;

CREATE OR REPLACE FUNCTION public.get_timesheets_page(search_text text DEFAULT ''::text, employee_filter uuid DEFAULT NULL::uuid, project_filter uuid DEFAULT NULL::uuid, status_filter text DEFAULT 'all'::text, page_number integer DEFAULT 1, calculated_at timestamp with time zone DEFAULT now())
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with recent as materialized (
 select * from public.time_entries where started_at >= calculated_at - interval '90 days' or status='active'
), matched as materialized (
 select * from recent where (employee_filter is null or employee_id=employee_filter)
 and (project_filter is null or job_id=project_filter)
 and (status_filter='all' or status=case when status_filter='complete' then 'completed' else status_filter end)
 and (coalesce(search_text,'')='' or strpos(lower(coalesce(employee_name,'')||' '||coalesce(job_name,'')),lower(search_text))>0)
), totals as (
 select count(*) as total,coalesce(sum(greatest(0,extract(epoch from
 (date_trunc('milliseconds',case when status='active' then calculated_at else coalesce(ended_at,calculated_at) end)-date_trunc('milliseconds',started_at)))/3600)),0) as hours from matched
), page as (
 select * from matched order by started_at desc,id asc limit 50
 offset (least(greatest(coalesce(page_number,1),1),greatest(1,((select total from totals)+49)/50))-1)*50
)
select jsonb_build_object('rows',coalesce((select jsonb_agg(to_jsonb(page) order by started_at desc,id asc) from page),'[]'::jsonb),
 'total',(select total from totals),'totalHours',(select hours from totals),'activeCount',(select count(*) from recent where status='active'),'calculatedAt',calculated_at);
$function$;

CREATE OR REPLACE FUNCTION public.get_unread_conversation_count()
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when private.is_org_manager(private.home_org_id()) then (
    select count(*)::integer from public.conversations
    where org_id = private.home_org_id() and is_unread and last_message_at is not null)
  else 0 end
$function$;

CREATE OR REPLACE FUNCTION public.get_workflow_settings()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  settings private.workflow_settings%rowtype;
begin
  select * into settings from private.workflow_settings where org_id = company;
  return jsonb_build_object('prompt', coalesce(settings.prompt, ''), 'skills', coalesce(settings.skills, '[]'::jsonb),
    'minutes', coalesce(settings.appointment_minutes, 60), 'followUpMax', coalesce(settings.follow_up_max, 3),
    'area', settings.service_area, 'people', public.workflow_people());
end
$function$;

CREATE OR REPLACE FUNCTION public.get_workspace_media_page(project_filters uuid[] DEFAULT NULL::uuid[], creator_filters text[] DEFAULT NULL::text[], media_filter text DEFAULT NULL::text, since_filter timestamp with time zone DEFAULT NULL::timestamp with time zone, until_filter date DEFAULT NULL::date, after_cursor jsonb DEFAULT NULL::jsonb, oldest_first boolean DEFAULT false, uploader_filter uuid DEFAULT NULL::uuid, tag_filters text[] DEFAULT NULL::text[], exclude_creators boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  result jsonb;
  direction text := case when oldest_first then 'asc' else 'desc' end;
  null_order text := case when oldest_first then 'first' else 'last' end;
  comparison text := case when oldest_first then '>' else '<' end;
  reverse_direction text := case when oldest_first then 'desc' else 'asc' end;
  reverse_null_order text := case when oldest_first then 'last' else 'first' end;
begin
  if cardinality(project_filters) > 100 or cardinality(creator_filters) > 100 or cardinality(tag_filters) > 30 then
    raise exception 'Too many filters';
  end if;
  -- Only fixed SQL keywords are interpolated. Filter values remain parameters.
  execute format($query$
    with batch as materialized (
      select * from public.admin_photo_feed p
      where ($1 is null or p.owner_id = any($1))
        and ($2 is null or (p.creator_name = any($2)) <> $9)
        and ($7 is null or exists (select 1 from public.job_media m where m.id = p.id and (m.uploaded_by = $7 or exists (
          select 1 from public.media_creator_links c
          where c.employee_id = $7 and c.source_provider = m.source_provider
            and c.creator_id = m.source_metadata->>'creator_id'
        ))))
        and (coalesce(cardinality($8),0)=0 or exists (select 1 from public.job_media m where m.id=p.id and m.source_metadata->'tags' ?| $8))
        and ($3 is null or p.media_type = $3)
        and ($4 is null or p.display_at >= $4)
        and ($5 is null or p.display_at < (($5 + 1)::timestamp at time zone 'America/Toronto'))
        and ($6 is null or
          (coalesce(p.captured_at, '-infinity'::timestamptz), p.created_at, p.id) %3$s
          (coalesce(($6->>'capturedAt')::timestamptz, '-infinity'::timestamptz),
           ($6->>'createdAt')::timestamptz, ($6->>'id')::uuid))
      order by p.captured_at %1$s nulls %2$s, p.created_at %1$s, p.id %1$s
      limit 61
    ), page as materialized (
      select * from batch
      order by captured_at %1$s nulls %2$s, created_at %1$s, id %1$s limit 60
    ), firsts as (
      -- The same first photo the job's own Photos tab counts from.
      select o.owner_id, (select min(coalesce(m.captured_at, m.created_at)) from public.job_media m
        where (m.job_id = o.owner_id or m.lead_id = o.owner_id)
          and m.source_metadata->>'photo_trashed_at' is null) as first_at
      from (select distinct owner_id from page) o
    )
    select jsonb_build_object(
      'items', coalesce((select jsonb_agg(jsonb_build_object(
        'id', id, 'ownerProjectId', owner_id, 'ownerKind', owner_kind,
        'projectName', project_name, 'address', address, 'mediaType', media_type,
        'mimeType', mime_type, 'durationMs', duration_ms, 'capturedAt', display_at,
        'creatorName', creator_name, 'description', description,
        'projectFirstAt', first_at
      ) order by captured_at %1$s nulls %2$s, created_at %1$s, id %1$s) from page left join firsts using (owner_id)), '[]'::jsonb),
      'nextCursor', case when (select count(*) from batch) > 60 then
        (select jsonb_build_object('capturedAt', captured_at, 'createdAt', created_at, 'id', id)
         from page order by captured_at %4$s nulls %5$s, created_at %4$s, id %4$s limit 1)
      end
    )
  $query$, direction, null_order, comparison, reverse_direction, reverse_null_order)
  into result using project_filters, creator_filters, media_filter, since_filter, until_filter, after_cursor, uploader_filter, tag_filters, exclude_creators;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_workspace_photo_feed_page(project_filter uuid DEFAULT NULL::uuid, creator_filter text DEFAULT NULL::text, media_filter text DEFAULT NULL::text, since_filter timestamp with time zone DEFAULT NULL::timestamp with time zone, until_filter date DEFAULT NULL::date, after_cursor jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
 SET plan_cache_mode TO 'force_custom_plan'
AS $function$
begin
return (with batch as materialized (
 select * from public.admin_photo_feed p
 where (project_filter is null or p.owner_id=project_filter) and (creator_filter is null or p.creator_name=creator_filter)
 and (media_filter is null or p.media_type=media_filter) and (since_filter is null or p.display_at>=since_filter) and (until_filter is null or p.display_at < ((until_filter+1)::timestamp at time zone 'America/Toronto'))
 and (after_cursor is null or
  (coalesce(p.captured_at,'-infinity'::timestamptz),p.created_at,p.id) <
  (coalesce((after_cursor->>'capturedAt')::timestamptz,'-infinity'::timestamptz),(after_cursor->>'createdAt')::timestamptz,(after_cursor->>'id')::uuid))
 order by p.captured_at desc nulls last,p.created_at desc,p.id desc limit 61
), page as materialized(select * from batch order by captured_at desc nulls last,created_at desc,id desc limit 60)
select jsonb_build_object('items',coalesce((select jsonb_agg(jsonb_build_object(
 'id',id,'ownerProjectId',owner_id,'ownerKind',owner_kind,'projectName',project_name,'address',address,'mediaType',media_type,'mimeType',mime_type,'durationMs',duration_ms,'capturedAt',display_at,'creatorName',creator_name,'description',description
 ) order by captured_at desc nulls last,created_at desc,id desc) from page),'[]'::jsonb),
 'nextCursor',case when (select count(*) from batch)>60 then (select jsonb_build_object('capturedAt',captured_at,'createdAt',created_at,'id',id) from page order by captured_at asc nulls first,created_at asc,id asc limit 1) end));
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_workspace_photo_feed_summary(project_filter uuid DEFAULT NULL::uuid, creator_filter text DEFAULT NULL::text, media_filter text DEFAULT NULL::text, since_filter timestamp with time zone DEFAULT NULL::timestamp with time zone, until_filter date DEFAULT NULL::date, include_options boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public', 'pg_temp'
 SET plan_cache_mode TO 'force_custom_plan'
AS $function$
begin
return (select jsonb_build_object('total',(select count(*) from public.admin_photo_feed p where (project_filter is null or p.owner_id=project_filter) and (creator_filter is null or p.creator_name=creator_filter) and (media_filter is null or p.media_type=media_filter) and (since_filter is null or p.display_at>=since_filter) and (until_filter is null or p.display_at < ((until_filter+1)::timestamp at time zone 'America/Toronto'))),
'projects',case when include_options then coalesce((select jsonb_agg(jsonb_build_array(owner_id,project_name) order by project_name collate "en-CA-x-icu",owner_id) from (select distinct owner_id,project_name from public.admin_photo_feed)p),'[]'::jsonb) end,
'creators',case when include_options then coalesce((select jsonb_agg(jsonb_build_array(creator_name,n) order by creator_name collate "en-CA-x-icu") from(select creator_name,count(*) n from public.admin_photo_feed group by creator_name)p),'[]'::jsonb) end));
end;
$function$;

CREATE OR REPLACE FUNCTION public.get_workspace_photo_tags()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(tag order by tag),'[]'::jsonb) from (
   select distinct value #>> '{}' as tag
   from public.job_media m
   cross join lateral jsonb_array_elements(case when jsonb_typeof(m.source_metadata->'tags')='array'
     then m.source_metadata->'tags' else '[]'::jsonb end) t(value)
   where jsonb_typeof(value)='string' and nullif(value #>> '{}','') is not null
     and m.source_metadata->>'photo_trashed_at' is null
 ) tags;
$function$;

CREATE OR REPLACE FUNCTION public.guard_historical_job_accounting_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  old_job_id uuid;
  new_job_id uuid;
begin
  if tg_op in ('UPDATE', 'DELETE') then
    old_job_id := old.job_id;
  end if;
  if tg_op in ('INSERT', 'UPDATE') then
    new_job_id := new.job_id;
  end if;

  if (
    old_job_id is not null
    and public.is_historical_job_accounting_locked(old_job_id)
  ) or (
    new_job_id is not null
    and public.is_historical_job_accounting_locked(new_job_id)
  ) then
    raise exception using
      errcode = 'P0001',
      message = 'Historical job accounting is locked before 2026-06-01.',
      detail = format(
        'Table %I rejected %s for locked job %s.',
        tg_table_name,
        tg_op,
        coalesce(new_job_id, old_job_id)
      ),
      hint = 'Archive new evidence without a job allocation, or explicitly request a narrow unlock for the named job.';
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.guard_historical_job_row_write()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  new_is_historical boolean;
begin
  if tg_op in ('INSERT', 'UPDATE') then
    new_is_historical :=
      new.started_on < date '2026-06-01'
      or (
        new.started_on is null
        and new.completed_on < date '2026-06-01'
      )
      or (
        new.started_on is null
        and new.completed_on is null
        and new.status in ('completed', 'archived')
      );
  end if;

  if tg_op = 'INSERT' and new_is_historical then
    raise exception using
      errcode = 'P0001',
      message = 'Creating historical jobs is locked before 2026-06-01.',
      detail = format('Rejected INSERT for job %s.', new.id),
      hint = 'Only jobs on or after the cutoff may be created without an explicit, named historical unlock.';
  end if;

  if tg_op = 'DELETE' and public.is_historical_job_accounting_locked(old.id) then
    raise exception using
      errcode = 'P0001',
      message = 'Historical job records are locked before 2026-06-01.',
      detail = format('Rejected DELETE for job %s.', old.id),
      hint = 'Do not delete historical jobs.';
  end if;

  if tg_op = 'UPDATE' then
    if public.is_historical_job_accounting_locked(old.id) then
      if (to_jsonb(new) - 'updated_at') is distinct from
         (to_jsonb(old) - 'updated_at') then
        raise exception using
          errcode = 'P0001',
          message = 'Historical job records are locked before 2026-06-01.',
          detail = format('Rejected substantive UPDATE for job %s.', old.id),
          hint = 'Do not change historical job identity, dates, values, status, visibility, or metadata.';
      end if;
    elsif new_is_historical then
      raise exception using
        errcode = 'P0001',
        message = 'Moving a job behind the historical cutoff is locked.',
        detail = format('Rejected UPDATE for job %s.', old.id),
        hint = 'A current job cannot be converted into a locked historical job without an explicit, named repair.';
    end if;
  end if;

  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.guard_project_workspace()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if tg_op='INSERT' and new.trashed_at is not null then raise exception 'Archive the project before moving it to trash.'; end if;
 if tg_op='UPDATE' then
  if new.project_id<>old.project_id or new.job_id is distinct from old.job_id or new.lead_id is distinct from old.lead_id then raise exception 'Project identity cannot change.'; end if;
  if old.trashed_at is not null then
   if old.trashed_at <= now()-interval '90 days' then raise exception 'The 90-day restore period has ended.'; end if;
   if new.trashed_at is not null and new.trashed_at<>old.trashed_at then raise exception 'Trash retention cannot be extended.'; end if;
  elsif new.trashed_at is not null and old.archived_at is null then raise exception 'Archive the project before moving it to trash.'; end if;
 end if;
 new.updated_at:=now();
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.import_customers(requested_batch uuid, requested_rows jsonb, requested_stage uuid DEFAULT NULL::uuid, send_drips boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  stage public.pipeline_stages%rowtype;
  item record;
  name_value text;
  email_value text;
  phone_value text;
  address_value text;
  source_value text;
  new_deal uuid;
  created integer := 0;
  duplicates integer := 0;
  invalid integer := 0;
  deals integer := 0;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can import customers.' using errcode = '42501';
  end if;
  if requested_batch is null or jsonb_typeof(requested_rows) is distinct from 'array'
    or jsonb_array_length(requested_rows) > 500 then
    raise exception 'Import up to 500 rows at a time.' using errcode = '22023';
  end if;
  if requested_stage is not null then
    select * into stage from public.pipeline_stages
    where id = requested_stage and org_id = company and pipeline = 'sales' and not is_closed;
    if not found then
      raise exception 'Choose an open sales pipeline column.' using errcode = 'P0002';
    end if;
  end if;
  perform private.set_acting_org(company);

  for item in
    select * from jsonb_to_recordset(requested_rows)
      as x(id uuid, name text, email text, phone text, address text, source text)
  loop
    name_value := nullif(btrim(item.name), '');
    email_value := nullif(lower(btrim(item.email)), '');
    phone_value := nullif(btrim(item.phone), '');
    address_value := nullif(btrim(item.address), '');
    source_value := nullif(btrim(item.source), '');
    if item.id is null or name_value is null or length(name_value) > 160
      or length(email_value) > 320
      or (email_value is not null and email_value !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$')
      or length(phone_value) > 60 or length(address_value) > 500 or length(source_value) > 120 then
      invalid := invalid + 1;
      continue;
    end if;
    if exists (select 1 from public.contacts where id = item.id) then
      if exists (select 1 from public.contacts where id = item.id and org_id = company
          and metadata ->> 'import_batch' = requested_batch::text) then
        created := created + 1;
        deals := deals + (select count(*) from public.leads
          where contact_id = item.id and metadata ->> 'import_batch' = requested_batch::text);
      else
        invalid := invalid + 1;
      end if;
      continue;
    end if;
    if exists (
      select 1 from public.contacts c
      where c.org_id = company and c.kind = 'customer'
        and ((email_value is not null and lower(btrim(c.email)) = email_value)
          or private.phone_match_key(c.phone) = private.phone_match_key(phone_value))) then
      duplicates := duplicates + 1;
      continue;
    end if;

    insert into public.contacts (id, org_id, kind, name, email, phone, normalized_email, normalized_phone, metadata)
    values (item.id, company, 'customer', name_value, email_value, phone_value, email_value,
      nullif(regexp_replace(coalesce(phone_value, ''), '[^0-9]', '', 'g'), ''),
      jsonb_strip_nulls(jsonb_build_object(
        'source', 'import', 'import_batch', requested_batch, 'created_by', auth.uid(),
        'address', address_value, 'lead_source', source_value)));
    created := created + 1;

    if stage.id is not null then
      new_deal := gen_random_uuid();
      -- Paused before the deal exists, so creating it queues no drips.
      insert into public.deal_settings (record_id, org_id, drips_paused) values (new_deal, company, true);
      insert into public.leads (id, contact_id, org_id, status, source, address, created_at, captured_at, metadata)
      values (new_deal, item.id, company, stage.record_status, source_value, address_value, now(), now(),
        jsonb_build_object('created_by', auth.uid(), 'import_batch', requested_batch));
      insert into public.pipeline_placements (record_id, org_id, stage_id) values (new_deal, company, stage.id);
      if send_drips then
        update public.deal_settings set drips_paused = false, updated_at = now() where record_id = new_deal;
        perform private.sync_drips(new_deal);
      end if;
      deals := deals + 1;
    end if;
  end loop;

  return jsonb_build_object('created', created, 'duplicates', duplicates, 'invalid', invalid, 'deals', deals);
end
$function$;

CREATE OR REPLACE FUNCTION public.import_quo_conversation(requested_org uuid, requested_conversation jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  participant text := private.e164(requested_conversation ->> 'participant');
  quo_name text := left(nullif(btrim(requested_conversation ->> 'name'), ''), 200);
  messages jsonb := case when jsonb_typeof(requested_conversation -> 'messages') = 'array'
    then requested_conversation -> 'messages' else '[]'::jsonb end;
  calls jsonb := case when jsonb_typeof(requested_conversation -> 'calls') = 'array'
    then requested_conversation -> 'calls' else '[]'::jsonb end;
  customer uuid;
  conversation uuid;
  record uuid;
  latest public.conversation_messages%rowtype;
  call_item jsonb;
  added integer;
begin
  if participant is null or jsonb_array_length(messages) + jsonb_array_length(calls) = 0 then
    return 0;
  end if;
  customer := private.match_contact(requested_org, 'sms', participant);
  conversation := private.conversation_for(requested_org, customer, participant);
  if customer is null and quo_name is not null then
    update public.conversations set name = quo_name where id = conversation and name is distinct from quo_name;
  end if;
  record := case when customer is not null then private.latest_record_for_contact(customer) end;

  with incoming as (
    select m ->> 'id' as provider_id,
      case when m ->> 'direction' = 'incoming' then 'inbound' else 'outbound' end as direction,
      nullif(btrim(m ->> 'from'), '') as from_address,
      nullif(btrim(m ->> 'to'), '') as to_address,
      left(coalesce(m ->> 'text', ''), 20000) as body,
      coalesce((
        select jsonb_agg(jsonb_build_object('url', a ->> 'url', 'contentType', a ->> 'type', 'name', null))
        from jsonb_array_elements(case when jsonb_typeof(m -> 'media') = 'array' then m -> 'media' else '[]'::jsonb end) a
        where nullif(a ->> 'url', '') is not null), '[]'::jsonb) as attachments,
      least(coalesce(private.try_timestamptz(m ->> 'createdAt'), now()), now()) as at
    from jsonb_array_elements(messages) m
    where nullif(m ->> 'id', '') is not null
  ), inserted as (
    insert into public.conversation_messages (
      org_id, conversation_id, direction, channel, from_address, to_address, body, attachments,
      record_id, provider_message_id, received_at)
    select requested_org, conversation, i.direction, 'sms', i.from_address, i.to_address, i.body, i.attachments,
      record, i.provider_id, i.at
    from incoming i
    where not exists (select 1 from public.outbound_messages om
      where om.org_id = requested_org and om.provider_message_id = i.provider_id)
    on conflict (org_id, channel, provider_message_id) where provider_message_id is not null do nothing
    returning 1
  )
  select count(*) into added from inserted;

  for call_item in select value from jsonb_array_elements(calls) loop
    if private.upsert_quo_call(requested_org, conversation, record, call_item) then
      added := added + 1;
    end if;
  end loop;

  select * into latest from public.conversation_messages
  where conversation_id = conversation order by received_at desc limit 1;
  if found then
    perform private.touch_conversation(conversation, latest.channel, latest.direction,
      private.stored_message_preview(latest), latest.received_at, null);
  end if;
  return added;
end
$function$;

CREATE OR REPLACE FUNCTION public.invite_to_company(requested_email text, requested_role text DEFAULT 'crew'::text, requested_org_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce(requested_org_id, private.web_org_id());
  address text := lower(btrim(coalesce(requested_email, '')));
  company_name text;
  invitation public.org_invitations%rowtype;
begin
  perform private.set_acting_org(company);
  if not private.is_org_manager(company) then
    raise exception 'Manager access required.' using errcode = '42501';
  end if;
  if address !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter a valid email address.' using errcode = '22023';
  end if;
  if requested_role not in ('admin', 'manager', 'crew') then
    raise exception 'Choose a role: admin, manager or crew.' using errcode = '22023';
  end if;
  if requested_role = 'admin' and private.org_role(company) not in ('owner', 'admin') then
    raise exception 'Only admins can invite admins.' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.org_members m join auth.users u on u.id = m.user_id
    where m.org_id = company and m.is_active and lower(u.email) = address
  ) then
    raise exception '% is already a member.', address using errcode = '22023';
  end if;
  if (select count(*) from public.org_invitations
      where org_id = company and created_at > now() - interval '1 day') >= 100 then
    raise exception 'Too many invitations today. Try again tomorrow.' using errcode = '22023';
  end if;

  insert into public.org_invitations (org_id, email, role, invited_by)
  values (company, address, requested_role, auth.uid())
  on conflict (org_id, email) where accepted_at is null and revoked_at is null
  do update set role = excluded.role, invited_by = excluded.invited_by,
                created_at = now(), expires_at = now() + interval '14 days'
  returning * into invitation;

  select name into company_name from public.organizations where id = company;
  return jsonb_build_object(
    'id', invitation.id, 'email', invitation.email, 'role', invitation.role,
    'company', company_name, 'expires_at', invitation.expires_at);
end
$function$;

CREATE OR REPLACE FUNCTION public.is_historical_job_accounting_locked(p_job_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select coalesce((
    select
      job.started_on < date '2026-06-01'
      or (
        job.started_on is null
        and job.completed_on < date '2026-06-01'
      )
      or (
        job.started_on is null
        and job.completed_on is null
        and job.status in ('completed', 'archived')
      )
    from public.jobs as job
    where job.id = p_job_id
  ), false);
$function$;

CREATE OR REPLACE FUNCTION public.link_conversation_contact(requested_conversation uuid, requested_contact uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype;
  linked uuid;
begin
  select * into conversation from public.conversations where id = requested_conversation;
  if not found or not private.is_org_manager(conversation.org_id) then
    raise exception 'Only managers can change conversations.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.contacts where id = requested_contact and org_id = conversation.org_id) then
    raise exception 'Choose a customer.' using errcode = '22023';
  end if;
  if conversation.contact_id is not null then
    return conversation.id;
  end if;
  linked := private.conversation_for(conversation.org_id, requested_contact, conversation.handle);
  update public.conversation_messages
  set record_id = private.latest_record_for_contact(requested_contact)
  where conversation_id = linked and record_id is null;
  update public.outbound_messages set contact_id = requested_contact, to_override = null
  where conversation_id = linked and contact_id is null;
  return linked;
end
$function$;

CREATE OR REPLACE FUNCTION public.list_agent_keys()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see agent keys.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', k.id, 'name', k.name, 'prefix', k.key_prefix, 'createdAt', k.created_at,
      'createdBy', coalesce(nullif(btrim(e.full_name), ''), e.email), 'lastUsedAt', k.last_used_at,
      'revokedAt', k.revoked_at) order by k.created_at desc)
    from private.agent_keys k
    left join public.employees e on e.id = k.created_by
    where k.org_id = company), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.list_calendar_events(requested_from timestamp with time zone, requested_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can see team calendars.' using errcode = '42501';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'userId', b.user_id,
      'personName', coalesce(nullif(btrim(e.full_name), ''), e.email, 'Team member'),
      'calendar', c.google_email, 'shared', c.blocks_everyone,
      'title', b.title, 'location', b.location,
      'startsAt', b.starts_at, 'endsAt', b.ends_at, 'allDay', b.all_day)
      order by b.starts_at)
    from private.calendar_busy b
    join private.calendar_connections c on c.user_id = b.user_id and c.org_id = company and c.status = 'connected'
    join public.org_members m on m.org_id = company and m.user_id = b.user_id and m.is_active
    join public.employees e on e.id = b.user_id
    where b.starts_at < requested_to and b.ends_at > requested_from
      and b.ends_at - b.starts_at <= interval '14 days'), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.manage_team_account(requested_actor uuid, requested_user uuid, requested_role text DEFAULT NULL::text, requested_active boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  shared_org uuid;
begin
  select target.org_id into shared_org
  from public.org_members target
  join public.org_members actor
    on actor.org_id = target.org_id
   and actor.user_id = requested_actor
   and actor.is_active
   and actor.role in ('owner', 'admin', 'manager')
  where target.user_id = requested_user
  limit 1;
  if shared_org is null then
    raise exception 'Manager access required.' using errcode = '42501';
  end if;
  perform private.set_acting_org(shared_org);
  return private.manage_team_account__unscoped(
    requested_actor, requested_user, requested_role, requested_active);
end
$function$;

CREATE OR REPLACE FUNCTION public.mark_lead_opened(requested_lead uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into public.lead_openings (lead_id, org_id, opened_by)
  select l.id, l.org_id, auth.uid()
  from public.leads l
  where l.id = requested_lead and l.org_id in (select private.my_org_ids())
  on conflict (lead_id) do nothing;
$function$;

CREATE OR REPLACE FUNCTION public.mark_notifications_read(requested_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  update public.notifications set read_at = now()
  where user_id = auth.uid() and read_at is null
    and (requested_ids is null or id = any(requested_ids));
  return public.get_my_unread_notification_count();
end
$function$;

CREATE OR REPLACE FUNCTION public.move_pipeline_card(requested_record uuid, requested_stage uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target public.pipeline_stages%rowtype;
  current_status text;
begin
  select * into target from public.pipeline_stages where id = requested_stage;
  if not found then
    raise exception 'Column not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(target.org_id) then
    raise exception 'Only managers can move cards.' using errcode = '42501';
  end if;
  perform private.set_acting_org(target.org_id);

  if target.pipeline = 'sales' then
    select status into current_status from public.leads
    where id = requested_record and org_id = target.org_id for update;
    if not found then
      raise exception 'Deal not found.' using errcode = 'P0002';
    end if;
    if current_status in ('won', 'cancelled') then
      raise exception 'This deal is already closed.' using errcode = '22023';
    end if;
    if current_status <> target.record_status then
      update public.leads set status = target.record_status, updated_at = now()
      where id = requested_record;
    end if;
  else
    select status into current_status from public.jobs
    where id = requested_record and org_id = target.org_id for update;
    if not found then
      raise exception 'Job not found.' using errcode = 'P0002';
    end if;
    if current_status not in ('scheduled', 'active', 'completed') then
      raise exception 'This job is cancelled or archived.' using errcode = '22023';
    end if;
    if current_status <> target.record_status then
      perform private.set_job_status__unscoped(requested_record, target.record_status);
    end if;
  end if;

  insert into public.pipeline_placements (record_id, org_id, stage_id)
  values (requested_record, target.org_id, target.id)
  on conflict (record_id) do update
    set stage_id = excluded.stage_id, moved_at = now(), moved_by = auth.uid();
end
$function$;

CREATE OR REPLACE FUNCTION public.move_pipeline_stage(requested_id uuid, requested_direction integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage public.pipeline_stages%rowtype;
  neighbour public.pipeline_stages%rowtype;
begin
  select * into stage from public.pipeline_stages where id = requested_id for update;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit the pipeline.' using errcode = '42501';
  end if;
  select * into neighbour from public.pipeline_stages
  where org_id = stage.org_id and pipeline = stage.pipeline
    and case when requested_direction < 0 then position < stage.position else position > stage.position end
  order by case when requested_direction < 0 then -position else position end
  limit 1 for update;
  if not found then
    return;
  end if;
  update public.pipeline_stages set position = neighbour.position, updated_at = now() where id = stage.id;
  update public.pipeline_stages set position = stage.position, updated_at = now() where id = neighbour.id;
end
$function$;

CREATE OR REPLACE FUNCTION public.move_project_media(requested_media uuid, requested_source uuid, requested_destination uuid, expected_revision text, requested_revision uuid, commit_move boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 select private.move_project_media(requested_media,requested_source,requested_destination,expected_revision,requested_revision,commit_move);
$function$;

CREATE OR REPLACE FUNCTION public.opt_out_of_messages(requested_message uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  message public.outbound_messages%rowtype;
begin
  select * into message from public.outbound_messages where id = requested_message;
  if not found or message.contact_id is null then
    return null;
  end if;
  insert into public.message_opt_outs (contact_id, channel, org_id)
  values (message.contact_id, message.channel, message.org_id)
  on conflict do nothing;
  update public.outbound_messages set status = 'cancelled', error = 'Customer opted out.'
  where contact_id = message.contact_id and channel = message.channel and status = 'queued';
  return (select name from public.organizations where id = message.org_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.prepare_account_deletion(requested_user uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  blocking_company text;
begin
  -- Don't strand a team: the last owner or admin of a company that still has
  -- other active members must hand it over first.
  select o.name into blocking_company
  from public.org_members me
  join public.organizations o on o.id = me.org_id
  where me.user_id = requested_user
    and me.is_active
    and me.role in ('owner', 'admin')
    and not exists (
      select 1 from public.org_members other
      where other.org_id = me.org_id and other.user_id <> requested_user
        and other.is_active and other.role in ('owner', 'admin'))
    and exists (
      select 1 from public.org_members other
      where other.org_id = me.org_id and other.user_id <> requested_user and other.is_active)
  limit 1;
  if blocking_company is not null then
    return jsonb_build_object('ok', false, 'reason', 'last_admin', 'company', blocking_company);
  end if;

  -- Companies with no one else left are suspended rather than orphaned.
  update public.organizations o
  set status = 'suspended', updated_at = now()
  where exists (select 1 from public.org_members m where m.org_id = o.id and m.user_id = requested_user and m.is_active)
    and not exists (select 1 from public.org_members m where m.org_id = o.id and m.user_id <> requested_user and m.is_active);

  update public.org_members set is_active = false, updated_at = now() where user_id = requested_user;
  delete from public.push_tokens where employee_id = requested_user;
  delete from public.employee_location_points where employee_id = requested_user;
  delete from public.employee_tracking_status where employee_id = requested_user;
  delete from public.location_alerts where employee_id = requested_user;
  -- Google Calendar: the token, busy times and records of the events it added.
  -- Events already on their calendar stay there; the token to remove them is gone.
  delete from private.calendar_sync_queue where user_id = requested_user;
  delete from private.calendar_event_links where user_id = requested_user;
  delete from private.calendar_busy where user_id = requested_user;
  delete from private.calendar_connections where user_id = requested_user;
  update public.employees
  set full_name = 'Deleted user', email = null, phone = null, job_title = null,
      is_active = false, updated_at = now()
  where id = requested_user;

  return jsonb_build_object('ok', true);
end
$function$;

CREATE OR REPLACE FUNCTION public.preview_drip_message(requested_subject text, requested_body text, requested_record uuid, requested_base_url text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  template text := coalesce(requested_subject, '') || ' ' || coalesce(requested_body, '');
  vals jsonb;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can preview drips.' using errcode = '42501';
  end if;
  if requested_record is not null and private.org_of_project(requested_record) is distinct from company then
    raise exception 'Deal or job not found.' using errcode = 'P0002';
  end if;
  vals := case when requested_record is null
    then private.sample_placeholder_values(company, requested_base_url)
    else private.placeholder_values(requested_record, company, null, requested_base_url,
      strpos(template, '{{portal_link}}') > 0) end;
  return jsonb_build_object(
    'subject', private.render_placeholders(requested_subject, vals),
    'body', private.render_placeholders(requested_body, vals),
    'empty', coalesce((
      select jsonb_agg(v.key order by v.key) from jsonb_each_text(vals) v
      where coalesce(v.value, '') = '' and strpos(template, '{{' || v.key || '}}') > 0), '[]'::jsonb));
end
$function$;

CREATE OR REPLACE FUNCTION public.preview_proposal(requested_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_quote public.quotes%rowtype;
begin
  select * into found_quote from public.quotes where id = requested_id;
  if not found or not private.is_org_manager(found_quote.org_id) then
    return null;
  end if;
  return private.proposal_document(found_quote, false);
end
$function$;

CREATE OR REPLACE FUNCTION public.project_directory_previews(requested_ids uuid[])
 RETURNS TABLE(project_id uuid, id uuid, media_type text)
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select p.project_id,m.id,m.media_type
  from unnest(requested_ids[1:40]) p(project_id)
  left join public.project_workspace w on w.project_id=p.project_id
  cross join lateral (
    select candidates.id,candidates.media_type from (
      select m.id,m.media_type,m.captured_at,m.created_at from public.job_media m
      where m.id=w.cover_media_id and coalesce(m.job_id,m.lead_id)=p.project_id
        and m.media_type='image' and m.source_metadata->>'photo_trashed_at' is null
      union
      (select m.id,m.media_type,m.captured_at,m.created_at from public.job_media m
       where (m.job_id=p.project_id or m.lead_id=p.project_id)
         and m.source_metadata->>'photo_trashed_at' is null
       order by m.captured_at desc nulls last,m.created_at desc,m.id desc limit 3)
    ) candidates
    order by coalesce(candidates.id=w.cover_media_id,false) desc,
      candidates.captured_at desc nulls last,candidates.created_at desc,candidates.id desc
    limit 3
  ) m;
$function$;

CREATE OR REPLACE FUNCTION public.project_gallery_filtered_page(requested_project_id uuid, requested_type text DEFAULT 'all'::text, requested_order text DEFAULT 'newest'::text, requested_creators text[] DEFAULT NULL::text[], requested_tags text[] DEFAULT NULL::text[], requested_from date DEFAULT NULL::date, requested_to date DEFAULT NULL::date, cursor_at timestamp with time zone DEFAULT NULL::timestamp with time zone, cursor_id uuid DEFAULT NULL::uuid, requested_limit integer DEFAULT 48)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
  if auth.uid() is null then raise exception 'Not signed in.' using errcode='42501'; end if;
  if requested_project_id is null or requested_type is null or requested_type not in ('all','image','video')
     or requested_order is null or requested_order not in ('newest','oldest')
     or requested_limit is null or requested_limit<1 or requested_limit>100
     or (cursor_at is null) <> (cursor_id is null)
     or requested_from>requested_to or cardinality(requested_creators)>100 or cardinality(requested_tags)>30 then
    raise exception 'Invalid gallery query.' using errcode='22023';
  end if;
  with filtered as materialized (
    select m.id,coalesce(m.captured_at,m.created_at) as taken_at
    from public.job_media m left join public.employees e on e.id=m.uploaded_by
    where (m.job_id=requested_project_id or m.lead_id=requested_project_id)
      and m.source_metadata->>'photo_trashed_at' is null
      and (requested_type='all' or m.media_type=requested_type)
      and (coalesce(cardinality(requested_creators),0)=0 or coalesce(nullif(m.source_metadata->>'creator_name',''),e.full_name)=any(requested_creators))
      and (coalesce(cardinality(requested_tags),0)=0 or m.source_metadata->'tags' ?| requested_tags)
      and (requested_from is null or coalesce(m.captured_at,m.created_at)>=requested_from::timestamp at time zone 'America/Toronto')
      and (requested_to is null or coalesce(m.captured_at,m.created_at)<(requested_to+1)::timestamp at time zone 'America/Toronto')
  ), page_ids as (
    select * from filtered
    where cursor_at is null
      or (requested_order='newest' and (taken_at,id)<(cursor_at,cursor_id))
      or (requested_order='oldest' and (taken_at,id)>(cursor_at,cursor_id))
    order by case when requested_order='newest' then taken_at end desc,
      case when requested_order='newest' then id end desc,
      case when requested_order='oldest' then taken_at end,
      case when requested_order='oldest' then id end
    limit requested_limit+1
  ), numbered as (
    select p.*,row_number() over(order by
      case when requested_order='newest' then taken_at end desc,
      case when requested_order='newest' then id end desc,
      case when requested_order='oldest' then taken_at end,
      case when requested_order='oldest' then id end) as position from page_ids p
  ), items as (
    select n.position,jsonb_build_object(
      'id',m.id,'mediaType',m.media_type,'mimeType',m.mime_type,
      'originalFilename',m.original_filename,'durationMs',m.duration_ms,
      'capturedAt',m.captured_at,'createdAt',m.created_at,
      'creatorName',coalesce(nullif(m.source_metadata->>'creator_name',''),e.full_name),
      'description',m.source_metadata->>'description',
      'tags',coalesce((select jsonb_agg(value) from jsonb_array_elements(case when jsonb_typeof(m.source_metadata->'tags')='array' then m.source_metadata->'tags' else '[]'::jsonb end) where jsonb_typeof(value)='string'),'[]'::jsonb),
      'revision',m.source_metadata->>'photo_revision',
      'trashRevision',m.source_metadata->>'photo_trash_revision'
    ) as item from numbered n join public.job_media m on m.id=n.id
    left join public.employees e on e.id=m.uploaded_by where n.position<=requested_limit
  ) select jsonb_build_object(
    'items',coalesce((select jsonb_agg(item order by position) from items),'[]'::jsonb),
    'total',(select count(*) from filtered),
    'hasMore',(select count(*)>requested_limit from page_ids),
    'cursor',(select jsonb_build_object('at',taken_at,'id',id) from numbered where position=requested_limit),
    'options',case when cursor_at is null then jsonb_build_object(
      'creators',coalesce((select jsonb_agg(name order by name) from (
        select distinct coalesce(nullif(m.source_metadata->>'creator_name',''),e.full_name) as name
        from public.job_media m left join public.employees e on e.id=m.uploaded_by
        where (m.job_id=requested_project_id or m.lead_id=requested_project_id)
          and m.source_metadata->>'photo_trashed_at' is null
      ) names where name is not null),'[]'::jsonb),
      'tags',coalesce((select jsonb_agg(tag order by tag) from (
        select distinct value #>> '{}' as tag from public.job_media m
        cross join lateral jsonb_array_elements(case when jsonb_typeof(m.source_metadata->'tags')='array' then m.source_metadata->'tags' else '[]'::jsonb end)
        where (m.job_id=requested_project_id or m.lead_id=requested_project_id)
          and m.source_metadata->>'photo_trashed_at' is null and jsonb_typeof(value)='string'
      ) tags),'[]'::jsonb),
      'firstTakenAt',(select min(coalesce(m.captured_at,m.created_at)) from public.job_media m
        where (m.job_id=requested_project_id or m.lead_id=requested_project_id)
          and m.source_metadata->>'photo_trashed_at' is null)
    ) else null end
  ) into result;
  return result;
end;
$function$;

CREATE OR REPLACE FUNCTION public.project_gallery_page(requested_project_id uuid, requested_type text DEFAULT 'all'::text, requested_order text DEFAULT 'newest'::text, requested_creator text DEFAULT NULL::text, requested_tag text DEFAULT NULL::text, requested_from date DEFAULT NULL::date, requested_to date DEFAULT NULL::date, cursor_at timestamp with time zone DEFAULT NULL::timestamp with time zone, cursor_id uuid DEFAULT NULL::uuid, requested_limit integer DEFAULT 48)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
 select public.project_gallery_filtered_page(requested_project_id,requested_type,requested_order,
 case when requested_creator is null then null else array[requested_creator] end,
 case when requested_tag is null then null else array[requested_tag] end,
 requested_from,requested_to,cursor_at,cursor_id,requested_limit);
$function$;

CREATE OR REPLACE FUNCTION public.publish_quote(requested_lead_id uuid, requested_quote_id uuid, requested_name text, requested_amount_cents bigint, requested_calculator_doc jsonb, requested_status text DEFAULT 'draft'::text)
 RETURNS quotes
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  lead_org uuid := (select org_id from public.leads where id = requested_lead_id);
begin
  if exists (select 1 from public.quotes where id = requested_quote_id and org_id <> lead_org) then
    raise exception 'Records can only link within one company.' using errcode = '42501';
  end if;
  perform private.set_acting_org(lead_org);
  return private.publish_quote__unscoped(
    requested_lead_id, requested_quote_id, requested_name, requested_amount_cents,
    requested_calculator_doc, requested_status);
end
$function$;

CREATE OR REPLACE FUNCTION public.purge_expired_employee_location_points(retention_days integer DEFAULT 60)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  removed_count bigint;
begin
  if auth.role() <> 'service_role' and not private.is_manager() then
    raise exception 'Manager access required';
  end if;
  delete from public.employee_location_points
  where captured_at < now() - make_interval(days => greatest(retention_days, 1));
  get diagnostics removed_count = row_count;
  return removed_count;
end
$function$;

CREATE OR REPLACE FUNCTION public.queue_customer_message(requested_record uuid, requested_channel text, requested_subject text, requested_body text, requested_attachments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.org_of_project(requested_record);
  message_id uuid := gen_random_uuid();
  customer uuid;
  conversation uuid;
  photos jsonb;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can message customers.' using errcode = '42501';
  end if;
  photos := private.clean_attachments(company, requested_attachments);
  if requested_channel not in ('email', 'sms')
    or (nullif(btrim(requested_body), '') is null and jsonb_array_length(photos) = 0) then
    raise exception 'Write a message to send.' using errcode = '22023';
  end if;
  if requested_channel = 'sms' and not exists (
    select 1 from private.org_messaging where org_id = company and quo_api_key is not null and quo_from_number is not null) then
    raise exception 'Connect Quo in Settings to send texts.' using errcode = '22023';
  end if;
  customer := coalesce((select contact_id from public.leads where id = requested_record),
    (select contact_id from public.jobs where id = requested_record));
  if customer is not null then
    conversation := private.conversation_for(company, customer, null);
  end if;
  insert into public.outbound_messages (id, org_id, record_id, contact_id, conversation_id, channel, subject, body, attachments)
  values (message_id, company, requested_record, customer, conversation,
    requested_channel, nullif(btrim(requested_subject), ''), btrim(requested_body), photos);
  if conversation is not null then
    perform private.touch_conversation(conversation, requested_channel, 'outbound',
      private.message_preview(requested_body, requested_subject, jsonb_array_length(photos) > 0), now(), false);
  end if;
  return message_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.quo_call(requested_org uuid, requested_id text, requested_voicemail jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stored public.conversation_messages%rowtype;
begin
  select * into stored from public.conversation_messages
  where org_id = requested_org and channel = 'call' and provider_message_id = requested_id;
  if not found then
    return null;
  end if;
  if jsonb_typeof(requested_voicemail) = 'object' then
    perform private.upsert_quo_call(requested_org, stored.conversation_id, stored.record_id,
      jsonb_build_object('id', requested_id, 'voicemail', requested_voicemail));
    select * into stored from public.conversation_messages where id = stored.id;
    perform private.touch_conversation(stored.conversation_id, 'call', stored.direction,
      private.stored_message_preview(stored), stored.received_at, null);
  end if;
  return jsonb_build_object('direction', stored.direction, 'call', stored.call);
end
$function$;

CREATE OR REPLACE FUNCTION public.quo_connection(requested_org uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  settings private.org_messaging%rowtype;
begin
  insert into private.org_messaging (org_id) values (requested_org) on conflict (org_id) do nothing;
  select * into settings from private.org_messaging where org_id = requested_org;
  return jsonb_build_object(
    'apiKey', settings.quo_api_key,
    'phoneNumberId', settings.quo_phone_number_id,
    'webhookIds', to_jsonb(array_remove(array[settings.quo_webhook_id, settings.quo_call_webhook_id], null)),
    'webhookToken', settings.quo_webhook_token);
end
$function$;

CREATE OR REPLACE FUNCTION public.quo_manager_org()
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can connect Quo.' using errcode = '42501';
  end if;
  return company;
end
$function$;

CREATE OR REPLACE FUNCTION public.quo_save_call_notes(requested_org uuid, requested_id text, requested_notes jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update public.conversation_messages
  set call = coalesce(call, '{}'::jsonb) || jsonb_strip_nulls(jsonb_build_object(
    'notesStatus', requested_notes ->> 'status',
    'summary', requested_notes -> 'summary',
    'nextSteps', requested_notes -> 'nextSteps',
    'transcript', left(requested_notes ->> 'transcript', 12000)))
  where org_id = requested_org and channel = 'call' and provider_message_id = requested_id
$function$;

CREATE OR REPLACE FUNCTION public.receive_inbound_message(requested_org uuid, requested_message jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  msg_channel text := requested_message ->> 'channel';
  msg_direction text := coalesce(requested_message ->> 'direction', 'inbound');
  provider_id text := nullif(btrim(requested_message ->> 'providerId'), '');
  reply_token text := lower(nullif(btrim(requested_message ->> 'replyToken'), ''));
  sender text := nullif(btrim(requested_message ->> 'from'), '');
  recipient text := nullif(btrim(requested_message ->> 'to'), '');
  msg_body text := left(coalesce(requested_message ->> 'body', ''), 20000);
  msg_subject text := left(nullif(btrim(requested_message ->> 'subject'), ''), 500);
  msg_attachments jsonb := coalesce(requested_message -> 'attachments', '[]'::jsonb);
  msg_at timestamptz := coalesce(nullif(requested_message ->> 'receivedAt', '')::timestamptz, now());
  company uuid := requested_org;
  replied public.outbound_messages%rowtype;
  ours uuid;
  counterpart text;
  handle text;
  customer uuid;
  record uuid;
  conversation uuid;
  message_id uuid;
  preview text;
  who text;
begin
  if msg_channel is null or msg_channel not in ('email', 'sms')
    or msg_direction not in ('inbound', 'outbound') then
    raise exception 'Unknown message.' using errcode = '22023';
  end if;
  if jsonb_typeof(msg_attachments) <> 'array' then
    msg_attachments := '[]'::jsonb;
  end if;
  if msg_at > now() + interval '1 hour' then
    msg_at := now();
  end if;

  if reply_token ~ '^[0-9a-f]{32}$' then
    select * into replied from public.outbound_messages
    where id = reply_token::uuid and (company is null or org_id = company);
    company := coalesce(company, replied.org_id);
  end if;
  if company is null then
    return jsonb_build_object('ignored', 'Unknown recipient.');
  end if;
  if provider_id is not null and exists (
    select 1 from public.conversation_messages
    where org_id = company and channel = msg_channel and provider_message_id = provider_id) then
    return jsonb_build_object('duplicate', true);
  end if;

  if msg_direction = 'outbound' then
    -- A text sent from here: by Quo's id, the opt-out link in it, or (when the
    -- report beats our own bookkeeping) the same words to the same number.
    select m.id into ours from public.outbound_messages m
    where m.org_id = company and m.channel = msg_channel
      and (m.provider_message_id = provider_id
        or m.id = private.try_uuid(substring(msg_body from '/u/([0-9a-fA-F-]{36})')))
    limit 1;
    if ours is null then
      select m.id into ours from public.outbound_messages m
      left join public.contacts c on c.id = m.contact_id
      where m.org_id = company and m.channel = msg_channel and m.status in ('sending', 'sent')
        and m.scheduled_for > now() - interval '1 day'
        and private.phone_key(coalesce(m.to_override, c.phone)) = private.phone_key(recipient)
        and position(btrim(m.body) in msg_body) > 0
      order by m.scheduled_for desc
      limit 1;
    end if;
    if ours is not null then
      update public.outbound_messages set delivered_at = coalesce(delivered_at, msg_at),
        provider_message_id = coalesce(provider_message_id, provider_id)
      where id = ours;
      return jsonb_build_object('delivered', ours);
    end if;
    counterpart := recipient;
  else
    counterpart := sender;
  end if;
  if counterpart is null then
    return jsonb_build_object('ignored', 'No sender.');
  end if;
  handle := case when msg_channel = 'email' then lower(counterpart) else coalesce(private.e164(counterpart), counterpart) end;

  -- An email reply belongs to the thread it answers; otherwise match the
  -- sender to a customer.
  if replied.id is not null and replied.to_override is null and replied.contact_id is not null then
    customer := replied.contact_id;
  end if;
  customer := coalesce(customer, private.match_contact(company, msg_channel, counterpart));
  if customer is null and replied.conversation_id is not null then
    conversation := replied.conversation_id;
  end if;
  conversation := coalesce(conversation, private.conversation_for(company, customer, handle));
  record := coalesce(replied.record_id, case when customer is not null then private.latest_record_for_contact(customer) end);

  insert into public.conversation_messages (
    org_id, conversation_id, direction, channel, from_address, to_address, subject, body,
    attachments, record_id, reply_to_message, provider_message_id, received_at)
  values (
    company, conversation, msg_direction, msg_channel, sender, recipient, msg_subject, msg_body,
    msg_attachments, record, replied.id, provider_id, msg_at)
  on conflict (org_id, channel, provider_message_id) where provider_message_id is not null do nothing
  returning id into message_id;
  if message_id is null then
    return jsonb_build_object('duplicate', true);
  end if;

  preview := private.message_preview(msg_body, msg_subject, jsonb_array_length(msg_attachments) > 0);
  perform private.touch_conversation(conversation, msg_channel, msg_direction, preview, msg_at,
    case when msg_direction = 'inbound' then true end);

  if msg_direction = 'inbound' then
    insert into private.org_messaging as s (org_id, last_text_received_at, last_email_received_at)
    values (company, case when msg_channel = 'sms' then now() end, case when msg_channel = 'email' then now() end)
    on conflict (org_id) do update set
      last_text_received_at = coalesce(excluded.last_text_received_at, s.last_text_received_at),
      last_email_received_at = coalesce(excluded.last_email_received_at, s.last_email_received_at);
    who := coalesce((select nullif(btrim(name), '') from public.contacts where id = customer), counterpart);
    perform private.notify_record(company, record, 'message_received',
      case msg_channel when 'sms' then 'New text from ' else 'New email from ' end || who,
      preview, '/inbox?c=' || conversation);
  end if;
  return jsonb_build_object('conversationId', conversation, 'messageId', message_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.receive_lead_intake(requested_token text, requested_source text, requested_lead jsonb, requested_payload jsonb, requested_dedupe_key text, requested_is_test boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid;
  source_kind text := case when requested_source in ('facebook', 'google') then requested_source else 'zapier' end;
  fields jsonb := coalesce(requested_lead, '{}'::jsonb);
  payload jsonb := coalesce(requested_payload, '{}'::jsonb);
  clean_name text := left(nullif(btrim(fields ->> 'name'), ''), 120);
  clean_email text := lower(nullif(btrim(fields ->> 'email'), ''));
  raw_phone text := left(nullif(btrim(fields ->> 'phone'), ''), 40);
  clean_phone text;
  lead_source text := left(coalesce(nullif(btrim(fields ->> 'source'), ''),
    case source_kind when 'facebook' then 'Meta Ads' when 'google' then 'Google Ads' else 'Webhook' end), 120);
  dedupe text := left(nullif(btrim(requested_dedupe_key), ''), 300);
  summary text;
  existing_lead uuid;
  customer uuid;
  deal uuid := gen_random_uuid();
  delivery uuid := gen_random_uuid();
  entry public.pipeline_stages%rowtype;
begin
  select t.org_id into company
  from private.lead_intake_tokens t
  join public.organizations o on o.id = t.org_id and o.status = 'active'
  where t.token = requested_token;
  if company is null or coalesce(requested_token, '') = '' then
    return jsonb_build_object('status', 'unauthorized');
  end if;

  if clean_email is not null
    and (char_length(clean_email) > 200 or clean_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$') then
    clean_email := null;
  end if;
  clean_phone := nullif(regexp_replace(coalesce(raw_phone, ''), '\D', '', 'g'), '');
  summary := left(coalesce(clean_name, clean_email, raw_phone, 'No name'), 160);

  if (select count(*) from private.lead_intake_deliveries
      where org_id = company and received_at > now() - interval '1 hour') >= 300 then
    return jsonb_build_object('status', 'rate_limited');
  end if;
  delete from private.lead_intake_deliveries where org_id = company and received_at < now() - interval '90 days';

  if coalesce(requested_is_test, false) then
    insert into private.lead_intake_deliveries (id, org_id, source, status, dedupe_key, summary, payload)
    values (delivery, company, source_kind, 'test', dedupe, summary, payload);
    return jsonb_build_object('status', 'test');
  end if;

  if dedupe is not null then
    perform pg_advisory_xact_lock(hashtextextended(company::text || ':' || dedupe, 0));
    select d.lead_id into existing_lead from private.lead_intake_deliveries d
    where d.org_id = company and d.dedupe_key = dedupe and d.status = 'created'
      and d.received_at > now() - interval '30 days'
    order by d.received_at desc limit 1;
    if found then
      insert into private.lead_intake_deliveries (id, org_id, source, status, dedupe_key, lead_id, summary, payload)
      values (delivery, company, source_kind, 'duplicate', dedupe, existing_lead, summary, payload);
      return jsonb_build_object('status', 'duplicate', 'leadId', existing_lead);
    end if;
  end if;

  if clean_email is null and clean_phone is null then
    insert into private.lead_intake_deliveries (id, org_id, source, status, dedupe_key, summary, error, payload)
    values (delivery, company, source_kind, 'rejected', dedupe, summary, 'No email or phone number.', payload);
    return jsonb_build_object('status', 'rejected', 'error', 'A lead needs an email or a phone number.');
  end if;
  clean_name := coalesce(clean_name, split_part(clean_email, '@', 1), raw_phone);

  perform set_config('serviceflow.org_id', company::text, true);

  select c.id into customer from public.contacts c
  where c.org_id = company and c.kind = 'customer'
    and ((clean_email is not null and (c.normalized_email = clean_email or lower(c.email) = clean_email))
      or (char_length(clean_phone) >= 7 and right(coalesce(nullif(c.normalized_phone, ''),
        regexp_replace(coalesce(c.phone, ''), '\D', '', 'g')), 10) = right(clean_phone, 10)))
  order by c.updated_at desc limit 1;
  if customer is null then
    customer := gen_random_uuid();
    insert into public.contacts (id, kind, name, email, phone, normalized_email, normalized_phone, metadata, org_id)
    values (customer, 'customer', clean_name, clean_email, raw_phone, clean_email, clean_phone,
      jsonb_build_object('source', 'lead_intake', 'intake_source', source_kind), company);
  else
    -- Fill in what the customer record was missing; never overwrite.
    update public.contacts set
      email = coalesce(email, clean_email), normalized_email = coalesce(normalized_email, clean_email),
      phone = coalesce(phone, raw_phone), normalized_phone = coalesce(normalized_phone, clean_phone),
      updated_at = now()
    where id = customer
      and ((email is null and clean_email is not null) or (phone is null and raw_phone is not null));
  end if;

  select * into entry from public.pipeline_stages
  where org_id = company and pipeline = 'sales' and not is_closed
  order by position limit 1;

  insert into public.leads (id, contact_id, status, source, address, city, province, postal_code,
    created_at, captured_at, metadata, org_id)
  values (deal, customer, coalesce(entry.record_status, 'new'), lead_source,
    left(nullif(btrim(fields ->> 'address'), ''), 300),
    left(nullif(btrim(fields ->> 'city'), ''), 120),
    left(nullif(btrim(fields ->> 'province'), ''), 80),
    left(nullif(btrim(fields ->> 'postalCode'), ''), 20),
    now(), now(),
    jsonb_build_object('created_by', 'lead_intake', 'intake', jsonb_strip_nulls(jsonb_build_object(
      'source', source_kind, 'deliveryId', delivery,
      'externalId', fields ->> 'externalId', 'form', fields ->> 'form', 'campaign', fields ->> 'campaign'))
      || jsonb_build_object('payload', payload)),
    company);
  if entry.id is not null then
    insert into public.pipeline_placements (record_id, org_id, stage_id, moved_by)
    values (deal, company, entry.id, null);
  end if;
  if nullif(btrim(fields ->> 'note'), '') is not null then
    insert into public.project_notes (org_id, project_id, body, created_by)
    values (company, deal, left(btrim(fields ->> 'note'), 4000), null);
  end if;

  insert into private.lead_intake_deliveries (id, org_id, source, status, dedupe_key, lead_id, summary, payload)
  values (delivery, company, source_kind, 'created', dedupe, deal, summary, payload);
  return jsonb_build_object('status', 'created', 'leadId', deal);
end
$function$;

CREATE OR REPLACE FUNCTION public.receive_quo_call(requested_org uuid, requested_call jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  incoming boolean := requested_call ->> 'direction' = 'incoming';
  counterpart text := private.e164(case when incoming then requested_call ->> 'from' else requested_call ->> 'to' end);
  customer uuid;
  conversation uuid;
  record uuid;
  added boolean;
  stored public.conversation_messages%rowtype;
begin
  if counterpart is null then
    return jsonb_build_object('ignored', 'No number.');
  end if;
  customer := private.match_contact(requested_org, 'sms', counterpart);
  conversation := private.conversation_for(requested_org, customer, counterpart);
  record := case when customer is not null then private.latest_record_for_contact(customer) end;
  added := private.upsert_quo_call(requested_org, conversation, record, requested_call);

  select * into stored from public.conversation_messages
  where org_id = requested_org and channel = 'call' and provider_message_id = requested_call ->> 'id';
  if found then
    perform private.touch_conversation(conversation, 'call', stored.direction, private.stored_message_preview(stored),
      stored.received_at,
      case when added and incoming and not coalesce((stored.call ->> 'answered')::boolean, false) then true end);
  end if;
  return jsonb_build_object('conversationId', conversation, 'added', added);
end
$function$;

CREATE OR REPLACE FUNCTION public.record_invoice_payment(requested_invoice uuid, requested_amount_cents bigint, requested_paid_on date, requested_method text, requested_reference text DEFAULT ''::text, requested_note text DEFAULT ''::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.invoices%rowtype := private.invoice_for_manager(requested_invoice);
  paid bigint := (select coalesce(sum(amount_cents), 0) from public.invoice_payments where invoice_id = requested_invoice);
begin
  if existing.status = 'void' then
    raise exception 'Void invoices can''t take payments.' using errcode = '22023';
  end if;
  if requested_amount_cents is null or requested_amount_cents <= 0 then
    raise exception 'Enter the amount received.' using errcode = '22023';
  end if;
  if paid + requested_amount_cents > existing.amount_cents then
    raise exception 'That is more than the % still owing.',
      to_char((existing.amount_cents - paid) / 100.0, 'FM$999,999,990.00') using errcode = '22023';
  end if;
  return private.apply_invoice_payment(existing, requested_amount_cents, requested_paid_on,
    requested_method, requested_reference, requested_note);
end
$function$;

CREATE OR REPLACE FUNCTION public.record_location_update(point jsonb, tracking jsonb DEFAULT NULL::jsonb)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(coalesce(
    (select org_id from public.time_entries
      where id = private.try_uuid(point ->> 'time_entry_id')
         or client_entry_id = nullif(btrim(point ->> 'client_entry_id'), '')
      limit 1),
    (select org_id from public.jobs where id = private.try_uuid(point ->> 'job_id'))));
  return private.record_location_update__unscoped(point, tracking);
end
$function$;

CREATE OR REPLACE FUNCTION public.record_message_delivery(requested_provider_id text, requested_event text, requested_detail text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  message public.outbound_messages%rowtype;
begin
  select * into message from public.outbound_messages
  where provider_message_id = requested_provider_id and requested_provider_id is not null
  limit 1;
  if not found then
    return;
  end if;
  if requested_event = 'delivered' then
    update public.outbound_messages set delivered_at = coalesce(delivered_at, now()) where id = message.id;
  elsif requested_event in ('bounced', 'failed', 'complained') then
    update public.outbound_messages set status = 'failed',
      error = left(case requested_event when 'bounced' then 'Bounced' when 'complained' then 'Marked as spam'
        else 'Not delivered' end || coalesce(': ' || nullif(btrim(requested_detail), ''), '') || '.', 1000)
    where id = message.id and status in ('sending', 'sent');
    if requested_event = 'complained' and message.contact_id is not null and message.to_override is null then
      insert into public.message_opt_outs (contact_id, channel, org_id, category)
      values (message.contact_id, message.channel, message.org_id, 'all')
      on conflict do nothing;
    end if;
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.record_stripe_payment(requested_org uuid, requested_event text, requested_invoice uuid, requested_amount_cents bigint, requested_fee_cents bigint, requested_payment_intent text, requested_paid_at timestamp with time zone)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target public.invoices%rowtype;
  paid bigint;
  result text;
  customer text;
  amount_text text := to_char(coalesce(requested_amount_cents, 0) / 100.0, 'FM$999,999,990.00');
begin
  if nullif(btrim(requested_event), '') is null or requested_org is null then
    raise exception 'Missing event.' using errcode = '22023';
  end if;
  insert into private.stripe_events (event_id, org_id, outcome)
  values (requested_event, requested_org, 'pending')
  on conflict (event_id) do nothing;
  if not found then
    return 'duplicate';
  end if;
  perform set_config('serviceflow.org_id', requested_org::text, true);

  select * into target from public.invoices
  where id = requested_invoice and org_id = requested_org
  for update;
  if not found then
    result := 'not_found';
  elsif coalesce(requested_amount_cents, 0) <= 0 or nullif(btrim(requested_payment_intent), '') is null then
    result := 'invalid';
  elsif exists (
    select 1 from public.invoice_payments
    where org_id = requested_org and source = 'stripe' and reference = btrim(requested_payment_intent)) then
    result := 'already_recorded';
  elsif target.status = 'void' then
    result := 'void';
  elsif public.is_historical_job_accounting_locked(target.job_id) then
    result := 'locked';
  else
    paid := (select coalesce(sum(amount_cents), 0) from public.invoice_payments where invoice_id = target.id);
    perform private.apply_invoice_payment(target, requested_amount_cents,
      (coalesce(requested_paid_at, now()) at time zone coalesce(
        (select timezone from public.organizations where id = requested_org), 'America/Toronto'))::date,
      'card', btrim(requested_payment_intent), 'Paid online with Stripe', 'stripe', requested_fee_cents);
    result := 'recorded';
  end if;
  update private.stripe_events set outcome = result, invoice_id = target.id where event_id = requested_event;

  if result in ('recorded', 'void', 'locked', 'not_found') then
    customer := (select c.name from public.jobs j join public.contacts c on c.id = j.contact_id where j.id = target.job_id);
    perform private.notify_record(
      requested_org, target.job_id, 'payment',
      case when result = 'recorded' then 'Card payment received' else 'Card payment needs review' end,
      case result
        when 'recorded' then concat_ws(' · ', amount_text || ' on invoice #' || target.number, customer,
          case when paid + requested_amount_cents > target.amount_cents then
            'Overpaid by ' || to_char((paid + requested_amount_cents - target.amount_cents) / 100.0, 'FM$999,999,990.00')
            || '; refund the difference in Stripe' end)
        when 'void' then amount_text || ' was paid online for void invoice #' || target.number
          || '. It wasn''t recorded; refund it in Stripe.'
        when 'locked' then amount_text || ' was paid online for invoice #' || target.number
          || ', whose job is locked by the June 1, 2026 accounting cutoff. It wasn''t recorded; review it in Stripe ('
          || btrim(requested_payment_intent) || ').'
        else amount_text || ' was paid online for an invoice that no longer exists. Review it in Stripe ('
          || coalesce(btrim(requested_payment_intent), requested_event) || ').'
      end,
      case when target.id is not null
        then '/jobs/' || target.job_id || '/invoices/' || target.id end);
  end if;
  return result;
end
$function$;

CREATE OR REPLACE FUNCTION public.record_time_entry_command(action text, command jsonb, next_command jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  requested_job uuid := private.try_uuid(command ->> 'job_id');
  requested_task uuid := private.try_uuid(command ->> 'task_id');
  entry_org uuid;
  job_org uuid;
begin
  if requested_job is null and requested_task is not null then
    select job_id into requested_job from public.job_tasks where id = requested_task;
  end if;
  select org_id into job_org from public.jobs where id = requested_job;
  select org_id into entry_org from public.time_entries
  where id = private.try_uuid(command ->> 'server_id')
     or client_entry_id = nullif(btrim(command ->> 'client_entry_id'), '')
  limit 1;
  if entry_org is not null and job_org is not null and entry_org <> job_org then
    raise exception 'This action spans two companies.' using errcode = '42501';
  end if;
  perform private.set_acting_org(coalesce(entry_org, job_org));
  return private.record_time_entry_command__unscoped(action, command, next_command);
end
$function$;

CREATE OR REPLACE FUNCTION public.regenerate_lead_intake_token()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  new_token text := private.new_lead_intake_token();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change lead intake.' using errcode = '42501';
  end if;
  insert into private.lead_intake_tokens (org_id, token, created_by)
  values (company, new_token, auth.uid())
  on conflict (org_id) do update set token = excluded.token, created_at = now(), created_by = auth.uid();
  return new_token;
end
$function$;

CREATE OR REPLACE FUNCTION public.register_push_token(payload jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  actor_id uuid := auth.uid();
  result_id uuid;
begin
  if actor_id is null or not exists (select 1 from private.my_org_ids()) then
    raise exception 'Active employee profile required';
  end if;
  insert into public.push_tokens (
    id, employee_id, expo_push_token, platform, device_push_token,
    app_version, is_active, last_registered_at, created_at, updated_at
  ) values (
    coalesce(nullif(payload ->> 'id', '')::uuid, extensions.gen_random_uuid()),
    actor_id,
    nullif(payload ->> 'expo_push_token', ''),
    coalesce(nullif(payload ->> 'platform', ''), 'unknown'),
    nullif(payload ->> 'device_push_token', ''),
    nullif(payload ->> 'app_version', ''),
    true,
    now(),
    now(),
    now()
  )
  on conflict (expo_push_token) do update set
    employee_id = actor_id,
    platform = excluded.platform,
    device_push_token = excluded.device_push_token,
    app_version = excluded.app_version,
    is_active = true,
    last_registered_at = now(),
    updated_at = now()
  returning id into result_id;
  return result_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.reply_to_conversation(requested_conversation uuid, requested_channel text, requested_subject text, requested_body text, requested_attachments jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  conversation public.conversations%rowtype;
  customer public.contacts%rowtype;
  destination text;
  message_id uuid := gen_random_uuid();
  clean_subject text := nullif(btrim(requested_subject), '');
  photos jsonb;
begin
  select * into conversation from public.conversations where id = requested_conversation;
  if not found or not private.is_org_manager(conversation.org_id) then
    raise exception 'Only managers can message customers.' using errcode = '42501';
  end if;
  photos := private.clean_attachments(conversation.org_id, requested_attachments);
  if requested_channel not in ('email', 'sms')
    or (nullif(btrim(requested_body), '') is null and jsonb_array_length(photos) = 0) then
    raise exception 'Write a message to send.' using errcode = '22023';
  end if;
  if conversation.contact_id is not null then
    select * into customer from public.contacts where id = conversation.contact_id;
    destination := nullif(btrim(case requested_channel when 'email' then customer.email else customer.phone end), '');
  elsif (requested_channel = 'email') = (conversation.handle like '%@%') then
    destination := conversation.handle;
  end if;
  if destination is null then
    raise exception '%', case requested_channel when 'email' then 'There is no email address to reply to.'
      else 'There is no phone number to text.' end using errcode = '22023';
  end if;
  if requested_channel = 'sms' and not exists (
    select 1 from private.org_messaging where org_id = conversation.org_id
      and quo_api_key is not null and quo_from_number is not null) then
    raise exception 'Connect Quo in Settings to send texts.' using errcode = '22023';
  end if;
  if requested_channel = 'email' and clean_subject is null then
    raise exception 'Add a subject.' using errcode = '22023';
  end if;

  insert into public.outbound_messages (
    id, org_id, record_id, contact_id, conversation_id, channel, subject, body, to_override, attachments)
  values (
    message_id, conversation.org_id,
    case when conversation.contact_id is not null then private.latest_record_for_contact(conversation.contact_id) end,
    conversation.contact_id, conversation.id, requested_channel,
    case when requested_channel = 'email' then left(clean_subject, 200) end,
    btrim(requested_body),
    case when conversation.contact_id is null then destination end,
    photos);
  perform private.touch_conversation(conversation.id, requested_channel, 'outbound',
    private.message_preview(requested_body, clean_subject, jsonb_array_length(photos) > 0), now(), false);
  return message_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.request_portal_appointment(requested_token text, requested_times jsonb, requested_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  person public.contacts%rowtype;
  times jsonb;
  clean_note text := nullif(btrim(coalesce(requested_note, '')), '');
  project uuid;
  project_kind text;
  summary text;
begin
  person := private.portal_contact(requested_token);
  if person.id is null then
    raise exception 'This link is not available.' using errcode = 'P0002';
  end if;
  times := private.clean_preferred_times(requested_times,
    (select timezone from public.organizations where id = person.org_id));
  if char_length(coalesce(clean_note, '')) > 1000 then
    raise exception 'Shorten your note to 1000 characters.' using errcode = '22023';
  end if;
  if jsonb_array_length(times) = 0 and clean_note is null then
    raise exception 'Choose a time or add a note.' using errcode = '22023';
  end if;
  if (select count(*) from public.appointment_requests
      where contact_id = person.id and created_at > now() - interval '1 day') >= 3 then
    raise exception 'You already sent a few requests today. We will be in touch.' using errcode = '54000';
  end if;
  perform set_config('serviceflow.org_id', person.org_id::text, true);

  select id, kind into project, project_kind from (
    select id, 'lead' as kind, 0 as rank, created_at from public.leads
    where contact_id = person.id and org_id = person.org_id and status not in ('won', 'lost', 'cancelled')
    union all
    select id, 'job', 1, created_at from public.jobs
    where org_id = person.org_id and (contact_id = person.id
        or lead_id in (select id from public.leads where contact_id = person.id))
      and status <> 'cancelled' and archived_at is null
    union all
    select id, 'lead', 2, created_at from public.leads where contact_id = person.id and org_id = person.org_id
  ) candidates
  order by rank, created_at desc
  limit 1;

  insert into public.appointment_requests (org_id, contact_id, project_id, preferred_times, note)
  values (person.org_id, person.id, project, times, clean_note);

  summary := concat_ws(' · ',
    case when jsonb_array_length(times) > 0 then 'Prefers ' || private.describe_preferred_times(times) end,
    clean_note);
  if project is not null then
    insert into public.project_notes (org_id, project_id, body, created_by)
    values (person.org_id, project, 'Appointment request from the customer portal: ' || summary, null);
  end if;
  perform private.notify_record(person.org_id, coalesce(project, person.id), 'appointment_request',
    'Appointment request from ' || person.name, left(summary, 1000),
    case when project is null then '/contacts/' || person.id
      when project_kind = 'job' then '/jobs/' || project
      else '/deals/' || project end);
end
$function$;

CREATE OR REPLACE FUNCTION public.resolve_reply_token(requested_token text)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select org_id from public.outbound_messages
  where requested_token ~ '^[0-9a-f]{32}$' and id = requested_token::uuid
$function$;

CREATE OR REPLACE FUNCTION public.revoke_agent_key(requested_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can turn off agent keys.' using errcode = '42501';
  end if;
  update private.agent_keys set revoked_at = now()
  where id = requested_id and org_id = company and revoked_at is null;
end
$function$;

CREATE OR REPLACE FUNCTION public.revoke_invitation(invitation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := (select org_id from public.org_invitations where id = invitation_id);
begin
  if company is null then
    raise exception 'Invitation not found.' using errcode = 'P0002';
  end if;
  perform private.set_acting_org(company);
  if not private.is_org_manager(company) then
    raise exception 'Manager access required.' using errcode = '42501';
  end if;
  update public.org_invitations
  set revoked_at = coalesce(revoked_at, now())
  where id = invitation_id and accepted_at is null;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_appointment(requested_id uuid, requested_project uuid, requested_title text, requested_starts_at timestamp with time zone, requested_ends_at timestamp with time zone, requested_assigned_to uuid, requested_location text, requested_notes text, requested_status text DEFAULT 'scheduled'::text, requested_kind text DEFAULT NULL::text, requested_notify boolean DEFAULT false, requested_message_rule_ids uuid[] DEFAULT NULL::uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.org_of_project(requested_project);
  existing public.appointments%rowtype;
  timing_changed boolean;
begin
  if company is null then
    raise exception 'Deal or job not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can book appointments.' using errcode = '42501';
  end if;
  if requested_assigned_to is not null and not exists (
    select 1 from public.org_members
    where org_id = company and user_id = requested_assigned_to and is_active) then
    raise exception 'Assign someone on your team.' using errcode = '22023';
  end if;
  if requested_status not in ('scheduled', 'completed', 'cancelled') then
    raise exception 'Unknown appointment status.' using errcode = '22023';
  end if;
  perform private.set_acting_org(company);

  select * into existing from public.appointments where id = requested_id for update;
  if found and existing.org_id <> company then
    raise exception 'Appointment belongs to another company.' using errcode = '42501';
  end if;
  timing_changed := existing.id is null
    or existing.starts_at is distinct from requested_starts_at
    or existing.ends_at is distinct from requested_ends_at
    or existing.status is distinct from requested_status
    or existing.kind is distinct from coalesce(requested_kind, existing.kind)
    or (requested_message_rule_ids is not null
      and existing.message_rule_ids is distinct from requested_message_rule_ids);

  insert into public.appointments as a (
    id, org_id, project_id, title, starts_at, ends_at, assigned_to, location, notes, status, kind,
    message_rule_ids)
  values (
    requested_id, company, requested_project, btrim(requested_title), requested_starts_at,
    requested_ends_at, requested_assigned_to, nullif(btrim(requested_location), ''),
    nullif(btrim(requested_notes), ''), requested_status, coalesce(requested_kind, 'estimate'),
    requested_message_rule_ids)
  on conflict (id) do update set
    project_id = excluded.project_id, title = excluded.title, starts_at = excluded.starts_at,
    ends_at = excluded.ends_at, assigned_to = excluded.assigned_to, location = excluded.location,
    notes = excluded.notes, status = excluded.status,
    kind = coalesce(requested_kind, a.kind),
    message_rule_ids = coalesce(requested_message_rule_ids, a.message_rule_ids), updated_at = now();

  update public.leads l set
    status = case when l.status in ('new', 'contacted') then 'estimate_scheduled' else l.status end,
    estimate_appointment_on = (
      select min((a.starts_at at time zone o.timezone)::date)
      from public.appointments a
      join public.organizations o on o.id = a.org_id
      where a.project_id = l.id and a.status = 'scheduled' and a.starts_at >= now() - interval '1 day'),
    updated_at = now()
  where l.id = requested_project;

  if timing_changed then
    perform private.queue_schedule_messages('appointment', requested_id,
      coalesce(requested_notify, false) and requested_status = 'scheduled',
      existing.id is not null and existing.starts_at is distinct from requested_starts_at);
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_booking_settings(requested_buffer_minutes integer, requested_travel_minutes integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change availability.' using errcode = '42501';
  end if;
  insert into private.booking_settings as s (org_id, buffer_minutes, travel_minutes)
  values (company, coalesce(requested_buffer_minutes, 0), coalesce(requested_travel_minutes, 30))
  on conflict (org_id) do update set buffer_minutes = excluded.buffer_minutes,
    travel_minutes = excluded.travel_minutes, updated_at = now();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_calculator_rates(requested_rates jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org(private.web_org_id());
  return private.save_calculator_rates__unscoped(requested_rates);
end
$function$;

CREATE OR REPLACE FUNCTION public.save_calendar_busy(requested_user uuid, requested_blocks jsonb, requested_error text DEFAULT NULL::text, requested_connection_error boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if requested_connection_error then
    update private.calendar_connections set status = 'error', last_error = left(requested_error, 500), updated_at = now()
    where user_id = requested_user and status = 'connected';
    return;
  end if;
  if requested_blocks is null then
    return;
  end if;
  delete from private.calendar_busy where user_id = requested_user;
  if not exists (
    select 1 from private.calendar_connections where user_id = requested_user and status = 'connected') then
    return;
  end if;
  insert into private.calendar_busy (user_id, starts_at, ends_at, title, location, all_day)
  select requested_user, b.starts_at, b.ends_at,
    left(nullif(btrim(b.title), ''), 300), left(nullif(btrim(b.location), ''), 500), coalesce(b.all_day, false)
  from jsonb_to_recordset(requested_blocks)
    b(starts_at timestamptz, ends_at timestamptz, title text, location text, all_day boolean)
  where b.starts_at is not null and b.ends_at > b.starts_at
  limit 4000;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_catalog_item(requested_id uuid, requested_name text, requested_description text, requested_unit_price_cents bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce((select org_id from public.catalog_items where id = requested_id), private.web_org_id());
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can edit the catalog.' using errcode = '42501';
  end if;
  insert into public.catalog_items as c (id, org_id, name, description, unit_price_cents)
  values (requested_id, company, btrim(requested_name), coalesce(requested_description, ''),
    coalesce(requested_unit_price_cents, 0))
  on conflict (id) do update set name = excluded.name, description = excluded.description,
    unit_price_cents = excluded.unit_price_cents, updated_at = now()
  where c.org_id = company;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_change_order(requested_id uuid, requested_job uuid, requested_name text, requested_items jsonb, requested_tax_rate numeric, requested_intro text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  job public.jobs%rowtype := private.require_open_job(requested_job);
  existing public.change_orders%rowtype;
  clean_items jsonb := private.clean_line_items(requested_items);
  sums record;
begin
  select * into sums from private.line_item_totals(clean_items, requested_tax_rate);
  select * into existing from public.change_orders where id = requested_id for update;
  if found then
    if existing.job_id <> requested_job then
      raise exception 'Change order belongs to another job.' using errcode = '42501';
    end if;
    if existing.status not in ('draft', 'sent', 'declined') then
      raise exception 'Accepted or cancelled change orders can''t be edited.' using errcode = '22023';
    end if;
    update public.change_orders set name = btrim(requested_name), line_items = clean_items,
      tax_rate_percent = coalesce(requested_tax_rate, 0), amount_cents = sums.total_cents,
      tax_cents = sums.tax_cents, intro = nullif(btrim(requested_intro), ''), updated_at = now()
    where id = requested_id;
  else
    insert into public.change_orders (
      id, org_id, job_id, number, name, line_items, tax_rate_percent, amount_cents, tax_cents, intro)
    values (
      requested_id, job.org_id, requested_job,
      coalesce((select max(number) from public.change_orders where job_id = requested_job), 0) + 1,
      btrim(requested_name), clean_items, coalesce(requested_tax_rate, 0), sums.total_cents,
      sums.tax_cents, nullif(btrim(requested_intro), ''));
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_company_branding(requested_logo_path text, requested_brand_color text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change branding.' using errcode = '42501';
  end if;
  if requested_logo_path is not null and requested_logo_path <> ''
    and split_part(requested_logo_path, '/', 1) <> company::text then
    raise exception 'Logo is stored under another company.' using errcode = '42501';
  end if;
  if requested_brand_color is not null and requested_brand_color <> ''
    and requested_brand_color !~ '^#[0-9a-fA-F]{6}$' then
    raise exception 'Choose a colour like #2f6bff.' using errcode = '22023';
  end if;
  update public.organizations set settings = settings
    || jsonb_build_object('logo_path', nullif(requested_logo_path, ''), 'brand_color', nullif(requested_brand_color, '')),
    updated_at = now()
  where id = company;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_company_profile(requested_name text, requested_trade text, requested_phone text, requested_address text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  perform private.set_acting_org(company);
  if coalesce(private.org_role(company) not in ('owner', 'admin'), true) then
    raise exception 'Admin access required.' using errcode = '42501';
  end if;
  if nullif(btrim(requested_name), '') is null or length(btrim(requested_name)) > 120 then
    raise exception 'Enter a company name (up to 120 characters).' using errcode = '22023';
  end if;
  if requested_trade is not null and requested_trade not in (
    'painting', 'plumbing', 'electrical', 'hvac', 'cleaning', 'landscaping',
    'general_contracting', 'other') then
    raise exception 'Choose a trade from the list.' using errcode = '22023';
  end if;
  if length(coalesce(requested_phone, '')) > 40 or length(coalesce(requested_address, '')) > 300 then
    raise exception 'Phone or address is too long.' using errcode = '22023';
  end if;

  update public.organizations
  set name = btrim(requested_name),
      trade = requested_trade,
      phone = nullif(btrim(requested_phone), ''),
      address = nullif(btrim(requested_address), ''),
      updated_at = now()
  where id = company;

  return public.get_company_settings();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_crew(requested_id uuid, requested_name text, requested_color text, requested_lead uuid, requested_members uuid[])
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  clean_name text := btrim(coalesce(requested_name, ''));
  members uuid[];
  previous uuid[];
  zone text;
  target uuid;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can manage crews.' using errcode = '42501';
  end if;
  if requested_id is null or char_length(clean_name) not between 1 and 60 then
    raise exception 'Enter a crew name of 60 characters or fewer.' using errcode = '22023';
  end if;
  if requested_color is null or requested_color not in ('blue', 'green', 'orange', 'purple', 'yellow', 'red', 'gray') then
    raise exception 'Choose a colour.' using errcode = '22023';
  end if;
  if exists (select 1 from public.crews where id = requested_id and org_id <> company) then
    raise exception 'Crew not found.' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.crews where org_id = company and lower(name) = lower(clean_name) and id <> requested_id) then
    raise exception 'Another crew already has that name.' using errcode = '23505';
  end if;
  members := array(
    select distinct x from unnest(coalesce(requested_members, '{}') || requested_lead) x where x is not null);
  if exists (
    select 1 from unnest(members) x
    where not exists (
      select 1 from public.org_members m join public.employees e on e.id = m.user_id
      where m.org_id = company and m.user_id = x and m.is_active and e.is_active)) then
    raise exception 'Choose people on your team.' using errcode = '22023';
  end if;

  perform private.set_acting_org(company);
  previous := array(select employee_id from public.crew_members where crew_id = requested_id);
  insert into public.crews (id, org_id, name, color, lead_employee_id)
  values (requested_id, company, clean_name, requested_color, requested_lead)
  on conflict (id) do update set name = excluded.name, color = excluded.color,
    lead_employee_id = excluded.lead_employee_id, updated_at = now();
  delete from public.crew_members where crew_id = requested_id and employee_id <> all(members);
  insert into public.crew_members (crew_id, employee_id, org_id)
  select requested_id, x, company from unnest(members) x
  on conflict do nothing;

  -- Unfinished jobs this crew has: added people join them, removed people leave.
  select timezone into zone from public.organizations where id = company;
  for target in
    select j.id from public.job_crews jc join public.jobs j on j.id = jc.job_id
    where jc.crew_id = requested_id and j.archived_at is null and j.status in ('scheduled', 'active')
      and coalesce(j.scheduled_end_on, j.scheduled_on, 'infinity'::date) >= (now() at time zone zone)::date
      and not public.is_historical_job_accounting_locked(j.id)
  loop
    perform private.set_job_assignment__unscoped(target, x, true)
    from unnest(members) x
    where x <> all(previous)
      and not exists (select 1 from public.job_assignments a
        where a.job_id = target and a.employee_id = x and a.status = 'active');
    perform private.set_job_assignment__unscoped(target, x, false)
    from unnest(previous) x
    where x <> all(members)
      and exists (select 1 from public.job_assignments a
        where a.job_id = target and a.employee_id = x and a.status = 'active');
  end loop;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_drip_step(requested_id uuid, requested_stage uuid, requested_delay_minutes integer, requested_channel text, requested_subject text, requested_body text, requested_enabled boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage public.pipeline_stages%rowtype;
begin
  select * into stage from public.pipeline_stages where id = requested_stage;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit drips.' using errcode = '42501';
  end if;
  insert into public.drip_steps as d (
    id, org_id, stage_id, position, delay_minutes, channel, subject, body, is_enabled)
  values (
    requested_id, stage.org_id, stage.id,
    coalesce((select max(position) from public.drip_steps where stage_id = stage.id), 0) + 1,
    requested_delay_minutes, requested_channel, nullif(btrim(requested_subject), ''),
    btrim(requested_body), coalesce(requested_enabled, true))
  on conflict (id) do update set
    delay_minutes = excluded.delay_minutes, channel = excluded.channel, subject = excluded.subject,
    body = excluded.body, is_enabled = excluded.is_enabled, updated_at = now()
  where d.stage_id = stage.id;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_invoice(requested_id uuid, requested_job uuid, requested_name text, requested_kind text, requested_items jsonb, requested_tax_rate numeric, requested_issued_on date, requested_due_on date, requested_notes text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  job public.jobs%rowtype := private.require_open_job(requested_job);
  existing public.invoices%rowtype;
  clean_items jsonb := private.clean_line_items(requested_items);
  sums record;
begin
  select * into sums from private.line_item_totals(clean_items, requested_tax_rate);
  select * into existing from public.invoices where id = requested_id for update;
  if found then
    if existing.job_id <> requested_job then
      raise exception 'Invoice belongs to another job.' using errcode = '42501';
    end if;
    if existing.status = 'void' then
      raise exception 'Void invoices can''t be edited.' using errcode = '22023';
    end if;
    if sums.total_cents < (select coalesce(sum(amount_cents), 0) from public.invoice_payments where invoice_id = requested_id) then
      raise exception 'The total can''t be less than the payments already recorded.' using errcode = '22023';
    end if;
    update public.invoices set name = btrim(requested_name), kind = requested_kind,
      line_items = clean_items, tax_rate_percent = coalesce(requested_tax_rate, 0),
      amount_cents = sums.total_cents, tax_cents = sums.tax_cents,
      issued_on = coalesce(requested_issued_on, issued_on), due_on = requested_due_on,
      notes = nullif(btrim(requested_notes), ''), updated_at = now()
    where id = requested_id;
  else
    insert into public.invoices (
      id, org_id, job_id, number, name, kind, line_items, tax_rate_percent, amount_cents,
      tax_cents, issued_on, due_on, notes)
    values (
      requested_id, job.org_id, requested_job, private.next_invoice_number(job.org_id),
      btrim(requested_name), requested_kind, clean_items, coalesce(requested_tax_rate, 0),
      sums.total_cents, sums.tax_cents, coalesce(requested_issued_on, current_date),
      requested_due_on, nullif(btrim(requested_notes), ''));
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_job_budget(requested_job_id uuid, requested_budget_minutes integer, requested_hourly_rate_cents integer DEFAULT NULL::integer, requested_amount_including_tax_cents bigint DEFAULT NULL::bigint, requested_notes text DEFAULT NULL::text)
 RETURNS job_budgets
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org((select org_id from public.jobs where id = requested_job_id));
  return private.save_job_budget__unscoped(
    requested_job_id, requested_budget_minutes, requested_hourly_rate_cents,
    requested_amount_including_tax_cents, requested_notes);
end
$function$;

CREATE OR REPLACE FUNCTION public.save_job_task(requested_job_id uuid, requested_task_id uuid, requested_title text, requested_notes text DEFAULT NULL::text, requested_budget_minutes integer DEFAULT NULL::integer, requested_sort_order integer DEFAULT 0)
 RETURNS job_tasks
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  job_org uuid := (select org_id from public.jobs where id = requested_job_id);
begin
  if exists (select 1 from public.job_tasks where id = requested_task_id and org_id <> job_org) then
    raise exception 'Records can only link within one company.' using errcode = '42501';
  end if;
  perform private.set_acting_org(job_org);
  return private.save_job_task__unscoped(
    requested_job_id, requested_task_id, requested_title, requested_notes,
    requested_budget_minutes, requested_sort_order);
end
$function$;

CREATE OR REPLACE FUNCTION public.save_labour_budget_settings(requested_hourly_rate_cents integer, requested_crew_hours_percent numeric, requested_cost_target_percent numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  perform private.set_acting_org(company);
  if coalesce(private.org_role(company) not in ('owner', 'admin'), true) then
    raise exception 'Admin access required.' using errcode = '42501';
  end if;
  if requested_hourly_rate_cents is null
    or requested_hourly_rate_cents < 100 or requested_hourly_rate_cents > 50000 then
    raise exception 'Enter an hourly rate between $1 and $500.' using errcode = '22023';
  end if;
  if requested_crew_hours_percent is null
    or requested_crew_hours_percent < 1 or requested_crew_hours_percent > 100 then
    raise exception 'Enter a crew hours percentage between 1 and 100.' using errcode = '22023';
  end if;
  if requested_cost_target_percent is null
    or requested_cost_target_percent < 1 or requested_cost_target_percent > 100 then
    raise exception 'Enter a labour cost target between 1 and 100.' using errcode = '22023';
  end if;

  update public.organizations
  set settings = jsonb_set(settings, '{labour_budget}',
        coalesce(settings -> 'labour_budget', '{}'::jsonb) || jsonb_build_object(
          'planning_hourly_rate_cents', requested_hourly_rate_cents,
          'allocation_percent', round(requested_crew_hours_percent, 1),
          'cost_target_percent', round(requested_cost_target_percent, 1))),
      updated_at = now()
  where id = company;

  return public.get_labour_budget_settings();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_message_preferences(requested_message uuid, requested_preferences jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  message public.outbound_messages%rowtype;
  channel_name text;
  choice text;
begin
  select * into message from public.outbound_messages where id = requested_message and to_override is null;
  if not found or message.contact_id is null then
    return null;
  end if;
  foreach channel_name in array array['email', 'sms'] loop
    choice := requested_preferences ->> channel_name;
    if choice is null then
      continue;
    end if;
    if choice not in ('none', 'drips', 'reminders', 'all') then
      raise exception 'Unknown preference.' using errcode = '22023';
    end if;
    delete from public.message_opt_outs where contact_id = message.contact_id and channel = channel_name;
    if choice <> 'none' then
      insert into public.message_opt_outs (contact_id, channel, org_id, category)
      values (message.contact_id, channel_name, message.org_id, choice);
    end if;
  end loop;
  return (select name from public.organizations where id = message.org_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.save_my_calendar_connection(requested_refresh_token text, requested_google_email text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  if auth.uid() is null or company is null or not private.is_org_member(company) then
    raise exception 'Sign in to connect a calendar.' using errcode = '42501';
  end if;
  if nullif(btrim(requested_refresh_token), '') is null then
    raise exception 'Google did not grant offline access. Try connecting again.' using errcode = '22023';
  end if;
  insert into private.calendar_connections as c (user_id, org_id, google_email, refresh_token)
  values (auth.uid(), company, nullif(btrim(requested_google_email), ''), requested_refresh_token)
  on conflict (user_id) do update set org_id = excluded.org_id, google_email = excluded.google_email,
    refresh_token = excluded.refresh_token, status = 'connected', last_error = null, updated_at = now();
  perform private.backfill_calendar(auth.uid());
end
$function$;

CREATE OR REPLACE FUNCTION public.save_page_document(requested_document_id uuid, requested_body text, expected_updated_at timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid;
  body text := coalesce(requested_body, '');
  saved timestamptz;
begin
  select d.org_id into company
  from public.project_documents d
  where d.id = requested_document_id and d.kind = 'page';
  if company is null then
    raise exception 'Page not found' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can edit pages.' using errcode = '42501';
  end if;
  if char_length(body) > 1000000 then
    raise exception 'This page is too long to save.' using errcode = '22023';
  end if;
  update public.project_documents
  set body_html = body, byte_size = char_length(body)
  where id = requested_document_id and updated_at = expected_updated_at
  returning updated_at into saved;
  return saved;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_payment_settings(requested_secret_key text, requested_webhook_secret text, requested_accept_cards boolean, requested_card_fee_percent numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  saved private.org_stripe%rowtype;
  new_key text := btrim(requested_secret_key);
  new_webhook text := btrim(requested_webhook_secret);
begin
  if company is null or coalesce(private.org_role(company) not in ('owner', 'admin'), true) then
    raise exception 'Only owners and admins can change payment settings.' using errcode = '42501';
  end if;
  if new_key like 'pk\_%' then
    raise exception 'That is the publishable key. Paste the secret key (sk_…) or a restricted key (rk_…).'
      using errcode = '22023';
  end if;
  if new_key <> '' and new_key !~ '^(sk|rk)_(test|live)_[A-Za-z0-9]{16,}$' then
    raise exception 'That doesn''t look like a Stripe secret key (sk_live_… or rk_live_…).' using errcode = '22023';
  end if;
  if new_webhook <> '' and new_webhook !~ '^whsec_[A-Za-z0-9+/=]{16,}$' then
    raise exception 'The webhook signing secret starts with whsec_.' using errcode = '22023';
  end if;
  if requested_card_fee_percent is null or requested_card_fee_percent < 0 or requested_card_fee_percent > 10 then
    raise exception 'The card fee must be between 0%% and 10%%.' using errcode = '22023';
  end if;
  select * into saved from private.org_stripe where org_id = company for update;
  new_key := case when new_key is null then saved.secret_key else nullif(new_key, '') end;
  new_webhook := case when new_webhook is null then saved.webhook_secret else nullif(new_webhook, '') end;
  if requested_accept_cards and (new_key is null or new_webhook is null) then
    raise exception 'Add the Stripe secret key and webhook signing secret before accepting cards.'
      using errcode = '22023';
  end if;
  insert into private.org_stripe as s (org_id, secret_key, webhook_secret, accept_cards, card_fee_percent)
  values (company, new_key, new_webhook, coalesce(requested_accept_cards, false),
    round(requested_card_fee_percent, 2))
  on conflict (org_id) do update set
    secret_key = excluded.secret_key,
    webhook_secret = excluded.webhook_secret,
    accept_cards = excluded.accept_cards,
    card_fee_percent = excluded.card_fee_percent,
    updated_at = now();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_photo_annotations(requested_project_id uuid, requested_media_id uuid, expected_revision text, requested_revision uuid, requested_document jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.save_photo_annotations(requested_project_id,requested_media_id,expected_revision,requested_revision,requested_document);
$function$;

CREATE OR REPLACE FUNCTION public.save_pipeline_stage(requested_id uuid, requested_pipeline text, requested_name text, requested_record_status text, requested_is_closed boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.pipeline_stages%rowtype;
  company uuid;
begin
  select * into existing from public.pipeline_stages where id = requested_id for update;
  company := coalesce(existing.org_id, private.home_org_id());
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can edit the pipeline.' using errcode = '42501';
  end if;
  if existing.id is null then
    insert into public.pipeline_stages (id, org_id, pipeline, name, position, record_status, is_closed)
    values (requested_id, company, requested_pipeline, btrim(requested_name),
      coalesce((select max(position) from public.pipeline_stages where org_id = company and pipeline = requested_pipeline), 0) + 1,
      requested_record_status, coalesce(requested_is_closed, false));
  else
    if requested_record_status <> existing.record_status and (
      exists (select 1 from public.pipeline_placements where stage_id = existing.id)
      or not exists (select 1 from public.pipeline_stages where org_id = company and pipeline = existing.pipeline
        and record_status = existing.record_status and id <> existing.id)) then
      raise exception 'Move the cards out of "%" before changing what it counts as.', existing.name using errcode = '22023';
    end if;
    update public.pipeline_stages set name = btrim(requested_name), record_status = requested_record_status,
      is_closed = coalesce(requested_is_closed, false), updated_at = now()
    where id = existing.id;
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_pipeline_view(requested_id uuid, requested_pipeline text, requested_name text, requested_config jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  clean_name text := btrim(coalesce(requested_name, ''));
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can save pipeline views.' using errcode = '42501';
  end if;
  if requested_id is null or requested_pipeline is null or requested_pipeline not in ('sales', 'jobs') then
    raise exception 'Unknown pipeline.' using errcode = '22023';
  end if;
  if char_length(clean_name) not between 1 and 60 then
    raise exception 'Name the view in 60 characters or fewer.' using errcode = '22023';
  end if;
  if requested_config is null or jsonb_typeof(requested_config) <> 'object'
    or pg_column_size(requested_config) > 8192 then
    raise exception 'That view has too many filters.' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.pipeline_views
    where user_id = auth.uid() and org_id = company and pipeline = requested_pipeline
      and lower(name) = lower(clean_name) and id <> requested_id) then
    raise exception 'You already have a view with that name.' using errcode = '23505';
  end if;
  insert into public.pipeline_views as v (id, org_id, user_id, pipeline, name, config)
  values (requested_id, company, auth.uid(), requested_pipeline, clean_name, requested_config)
  on conflict (id) do update set name = excluded.name, config = excluded.config, updated_at = now()
  where v.user_id = auth.uid() and v.org_id = company and v.pipeline = excluded.pipeline;
  if not found then
    raise exception 'View not found.' using errcode = 'P0002';
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_portal_preferences(requested_token text, requested_email text, requested_sms text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  person public.contacts%rowtype;
  channel_name text;
  mode text;
  category_name text;
begin
  person := private.portal_contact(requested_token);
  if person.id is null then
    raise exception 'This link is not available.' using errcode = 'P0002';
  end if;
  if requested_email is null or requested_email not in ('all', 'no_drips', 'no_reminders', 'none')
    or requested_sms is null or requested_sms not in ('all', 'no_drips', 'no_reminders', 'none') then
    raise exception 'Choose a setting for email and texts.' using errcode = '22023';
  end if;
  foreach channel_name in array array['email', 'sms'] loop
    mode := case channel_name when 'email' then requested_email else requested_sms end;
    category_name := case mode when 'none' then 'all' when 'no_drips' then 'drips'
      when 'no_reminders' then 'reminders' end;
    delete from public.message_opt_outs
    where contact_id = person.id and channel = channel_name
      and category is distinct from category_name;
    if category_name is not null then
      insert into public.message_opt_outs (contact_id, channel, org_id, category)
      values (person.id, channel_name, person.org_id, category_name)
      on conflict do nothing;
      update public.outbound_messages set status = 'cancelled', error = 'Customer opted out.'
      where contact_id = person.id and channel = channel_name and status = 'queued'
        and (category_name = 'all'
          or (category_name = 'drips' and drip_step_id is not null)
          or (category_name = 'reminders' and reminder_rule_id is not null));
    end if;
  end loop;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_project_note(requested_id uuid, requested_project uuid, requested_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.require_project_manager(requested_project);
begin
  insert into public.project_notes as n (id, org_id, project_id, body)
  values (requested_id, company, requested_project, btrim(requested_body))
  on conflict (id) do update set body = excluded.body, updated_at = now()
  where n.project_id = requested_project;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_project_profile(requested_project_id uuid, requested_section text, requested_name text DEFAULT NULL::text, requested_email text DEFAULT NULL::text, requested_phone text DEFAULT NULL::text, requested_address text DEFAULT NULL::text, requested_customer_notes text DEFAULT NULL::text, requested_description text DEFAULT NULL::text, requested_project_notes text DEFAULT NULL::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  project_org uuid := private.org_of_project(requested_project_id);
begin
  if project_org is not null and auth.uid() is not null and not private.is_org_manager(project_org) then
    raise exception 'Manager access required.' using errcode = '42501';
  end if;
  perform private.set_acting_org(project_org);
  return private.save_project_profile__unscoped(
    requested_project_id, requested_section, requested_name, requested_email,
    requested_phone, requested_address, requested_customer_notes,
    requested_description, requested_project_notes);
end
$function$;

CREATE OR REPLACE FUNCTION public.save_proposal(requested_id uuid, requested_lead uuid, requested_name text, requested_items jsonb, requested_tax_rate numeric, requested_deposit_percent numeric, requested_deposit_cents bigint, requested_intro text, requested_terms text, requested_template uuid DEFAULT NULL::uuid, requested_packages jsonb DEFAULT '[]'::jsonb, requested_selected_package text DEFAULT NULL::text, requested_discount_percent numeric DEFAULT NULL::numeric, requested_discount_cents bigint DEFAULT NULL::bigint, requested_valid_until date DEFAULT NULL::date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_lead public.leads%rowtype;
  existing public.quotes%rowtype;
  package_list jsonb;
  chosen text;
  clean_items jsonb;
  sums record;
begin
  select * into source_lead from public.leads where id = requested_lead for update;
  if not found then
    raise exception 'Deal not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(source_lead.org_id) then
    raise exception 'Only managers can edit proposals.' using errcode = '42501';
  end if;
  perform private.set_acting_org(source_lead.org_id);
  if requested_deposit_percent is not null and requested_deposit_cents is not null then
    raise exception 'Choose a deposit percent or amount, not both.' using errcode = '22023';
  end if;
  perform private.check_discount(requested_discount_percent, requested_discount_cents);
  package_list := private.clean_packages(requested_packages);
  chosen := private.chosen_package(package_list, requested_selected_package);
  clean_items := private.clean_proposal_items(requested_items, package_list, chosen);
  select * into sums from private.line_item_totals(
    clean_items, requested_tax_rate, requested_discount_percent, requested_discount_cents);

  select * into existing from public.quotes where id = requested_id for update;
  if found then
    if existing.lead_id <> requested_lead then
      raise exception 'Proposal belongs to another deal.' using errcode = '42501';
    end if;
    if existing.status in ('accepted', 'superseded') then
      raise exception 'Accepted proposals can''t be edited. Add a change order instead.' using errcode = '22023';
    end if;
    update public.quotes set
      name = coalesce(nullif(btrim(requested_name), ''), name),
      line_items = clean_items, tax_rate_percent = coalesce(requested_tax_rate, 0),
      deposit_percent = requested_deposit_percent, deposit_cents = requested_deposit_cents,
      intro = nullif(btrim(requested_intro), ''), terms = nullif(btrim(requested_terms), ''),
      packages = package_list, selected_package_id = chosen,
      discount_percent = requested_discount_percent, discount_cents = requested_discount_cents,
      valid_until = requested_valid_until,
      amount_cents = sums.total_cents, tax_cents = sums.tax_cents, updated_at = now()
    where id = requested_id;
  else
    insert into public.quotes (
      id, lead_id, name, status, amount_cents, tax_cents, source, line_items, tax_rate_percent,
      deposit_percent, deposit_cents, intro, terms, template_id, packages, selected_package_id,
      discount_percent, discount_cents, valid_until, metadata, created_at, updated_at)
    values (
      requested_id, requested_lead, coalesce(nullif(btrim(requested_name), ''), 'Proposal'), 'draft',
      sums.total_cents, sums.tax_cents, 'proposal', clean_items, coalesce(requested_tax_rate, 0),
      requested_deposit_percent, requested_deposit_cents, nullif(btrim(requested_intro), ''),
      nullif(btrim(requested_terms), ''), requested_template, package_list, chosen,
      requested_discount_percent, requested_discount_cents, requested_valid_until,
      jsonb_build_object('created_by', auth.uid()), now(), now());
    if source_lead.status in ('new', 'contacted', 'estimate_scheduled') then
      update public.leads set status = 'estimated', updated_at = now() where id = source_lead.id;
    end if;
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_proposal_page(requested_page jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.web_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change the proposal page.' using errcode = '42501';
  end if;
  if jsonb_typeof(requested_page) is distinct from 'object' or pg_column_size(requested_page) > 300000 then
    raise exception 'These proposal page settings are not valid.' using errcode = '22023';
  end if;
  if exists (
    select 1
    from (
      select requested_page ->> 'heroPath' as path
      union all
      select block ->> 'path'
      from jsonb_array_elements(
        case when jsonb_typeof(requested_page -> 'blocks') = 'array' then requested_page -> 'blocks' else '[]'::jsonb end
      ) as block
    ) files
    where coalesce(files.path, '') <> '' and split_part(files.path, '/', 1) <> company::text
  ) then
    raise exception 'An image on this page is stored under another company.' using errcode = '42501';
  end if;
  update public.organizations
  set settings = settings || jsonb_build_object('proposal_page', requested_page), updated_at = now()
  where id = company;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_proposal_template(requested_id uuid, requested_name text, requested_items jsonb, requested_tax_rate numeric, requested_deposit_percent numeric, requested_deposit_cents bigint, requested_intro text, requested_terms text, requested_packages jsonb DEFAULT '[]'::jsonb, requested_selected_package text DEFAULT NULL::text, requested_discount_percent numeric DEFAULT NULL::numeric, requested_discount_cents bigint DEFAULT NULL::bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce(
    (select org_id from public.proposal_templates where id = requested_id),
    private.home_org_id());
  package_list jsonb := private.clean_packages(requested_packages);
  chosen text := private.chosen_package(package_list, requested_selected_package);
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can edit templates.' using errcode = '42501';
  end if;
  perform private.check_discount(requested_discount_percent, requested_discount_cents);
  insert into public.proposal_templates as t (
    id, org_id, name, line_items, tax_rate_percent, deposit_percent, deposit_cents, intro, terms,
    packages, selected_package_id, discount_percent, discount_cents)
  values (
    requested_id, company, btrim(requested_name),
    private.clean_proposal_items(requested_items, package_list, chosen),
    coalesce(requested_tax_rate, 0), requested_deposit_percent, requested_deposit_cents,
    nullif(btrim(requested_intro), ''), nullif(btrim(requested_terms), ''),
    package_list, chosen, requested_discount_percent, requested_discount_cents)
  on conflict (id) do update set
    name = excluded.name, line_items = excluded.line_items,
    tax_rate_percent = excluded.tax_rate_percent, deposit_percent = excluded.deposit_percent,
    deposit_cents = excluded.deposit_cents, intro = excluded.intro, terms = excluded.terms,
    packages = excluded.packages, selected_package_id = excluded.selected_package_id,
    discount_percent = excluded.discount_percent, discount_cents = excluded.discount_cents,
    updated_at = now()
  where t.org_id = company;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_quo_connection(requested_org uuid, requested_connection jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update private.org_messaging set
    quo_api_key = nullif(btrim(requested_connection ->> 'apiKey'), ''),
    quo_phone_number_id = requested_connection ->> 'phoneNumberId',
    quo_from_number = requested_connection ->> 'number',
    quo_line_name = left(nullif(btrim(requested_connection ->> 'lineName'), ''), 200),
    quo_webhook_id = requested_connection ->> 'webhookId',
    quo_webhook_secret = nullif(requested_connection ->> 'webhookSecret', ''),
    quo_call_webhook_id = requested_connection ->> 'callWebhookId',
    quo_call_webhook_secret = nullif(requested_connection ->> 'callWebhookSecret', ''),
    quo_sync_status = 'running',
    quo_sync_cursor = null,
    quo_sync_since = null,
    quo_sync_started_at = now(),
    quo_sync_finished_at = null,
    quo_sync_error = null,
    quo_sync_lease_until = null,
    quo_synced_conversations = 0,
    updated_at = now()
  where org_id = requested_org;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_quo_sync_progress(requested_org uuid, requested_progress jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  next_status text := coalesce(requested_progress ->> 'status', 'running');
begin
  if next_status not in ('running', 'done', 'failed') then
    raise exception 'Unknown status.' using errcode = '22023';
  end if;
  update private.org_messaging set
    quo_sync_status = next_status,
    quo_sync_cursor = case when next_status = 'running' then requested_progress -> 'cursor' end,
    quo_synced_conversations = quo_synced_conversations
      + greatest(coalesce((requested_progress ->> 'conversations')::integer, 0), 0),
    quo_sync_error = case when next_status = 'failed' then left(requested_progress ->> 'error', 500) end,
    quo_sync_finished_at = case when next_status <> 'running' then now() end,
    quo_sync_lease_until = case when next_status = 'running' and not coalesce((requested_progress ->> 'release')::boolean, false)
      then now() + interval '3 minutes' end
  where org_id = requested_org and quo_sync_status = 'running';
end
$function$;

CREATE OR REPLACE FUNCTION public.save_reminder_rule(requested_id uuid, requested_target text, requested_appointment_kind text, requested_trigger text, requested_offset_minutes integer, requested_channel text, requested_subject text, requested_body text, requested_enabled boolean, requested_checked_by_default boolean DEFAULT true)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := coalesce((select org_id from public.reminder_rules where id = requested_id), private.web_org_id());
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can edit reminders.' using errcode = '42501';
  end if;
  insert into public.reminder_rules as r (
    id, org_id, target, appointment_kind, trigger, offset_minutes, channel, subject, body, is_enabled,
    checked_by_default)
  values (
    requested_id, company, requested_target,
    case when requested_target = 'appointment' then nullif(requested_appointment_kind, '') end,
    requested_trigger, case when requested_trigger = 'reminder' then coalesce(requested_offset_minutes, 0) else 0 end,
    requested_channel, nullif(btrim(requested_subject), ''), btrim(requested_body), coalesce(requested_enabled, true),
    coalesce(requested_checked_by_default, true))
  on conflict (id) do update set
    target = excluded.target, appointment_kind = excluded.appointment_kind, trigger = excluded.trigger,
    offset_minutes = excluded.offset_minutes, channel = excluded.channel, subject = excluded.subject,
    body = excluded.body, is_enabled = excluded.is_enabled,
    checked_by_default = excluded.checked_by_default, updated_at = now()
  where r.org_id = company;
  -- Turning a rule off stops what it already queued.
  if not coalesce(requested_enabled, true) then
    update public.outbound_messages set status = 'cancelled', error = 'Reminder turned off.'
    where reminder_rule_id = requested_id and status = 'queued';
  end if;
  return requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_reply_to_email(requested_reply_to_email text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change messaging settings.' using errcode = '42501';
  end if;
  insert into private.org_messaging as m (org_id, reply_to_email)
  values (company, nullif(btrim(requested_reply_to_email), ''))
  on conflict (org_id) do update set reply_to_email = excluded.reply_to_email, updated_at = now();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_review_settings(requested_link text, requested_review_delay_days integer, requested_aftercare_delay_days integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  link text := nullif(btrim(requested_link), '');
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can change review settings.' using errcode = '42501';
  end if;
  if link is not null and (link !~* '^https?://[^\s/]+\.[^\s]+$' or char_length(link) > 500) then
    raise exception 'Enter the full review link, starting with https://' using errcode = '22023';
  end if;
  if requested_review_delay_days is null or requested_review_delay_days not between 0 and 365
    or requested_aftercare_delay_days is null or requested_aftercare_delay_days not between 0 and 365 then
    raise exception 'Choose between 0 and 365 days.' using errcode = '22023';
  end if;
  update public.organizations set
    settings = coalesce(settings, '{}'::jsonb) || jsonb_build_object('reviews', jsonb_build_object(
      'link', link,
      'request_delay_days', requested_review_delay_days,
      'aftercare_delay_days', requested_aftercare_delay_days)),
    updated_at = now()
  where id = company;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_team_availability(requested_user uuid, requested_takes_bookings boolean, requested_hours jsonb, requested_max_per_day integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  clean jsonb := private.clean_booking_hours(coalesce(requested_hours, '[]'::jsonb));
begin
  if company is null or not (private.is_org_manager(company) or requested_user = auth.uid()) then
    raise exception 'Only managers can change someone else''s hours.' using errcode = '42501';
  end if;
  if not exists (select 1 from public.org_members where org_id = company and user_id = requested_user and is_active) then
    raise exception 'Pick someone on your team.' using errcode = '22023';
  end if;
  if requested_takes_bookings and jsonb_array_length(clean) = 0 then
    raise exception 'Add at least one day.' using errcode = '22023';
  end if;
  if requested_max_per_day is not null and requested_max_per_day not between 1 and 20 then
    raise exception 'Pick a daily limit between 1 and 20.' using errcode = '22023';
  end if;
  insert into private.team_availability as a (org_id, user_id, takes_bookings, hours, max_per_day)
  values (company, requested_user, coalesce(requested_takes_bookings, false), clean, requested_max_per_day)
  on conflict (org_id, user_id) do update set takes_bookings = excluded.takes_bookings,
    hours = excluded.hours, max_per_day = excluded.max_per_day, updated_at = now();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_travel_times(requested_rows jsonb)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  insert into private.travel_times as t (from_key, to_key, seconds, meters)
  select left(r.from_key, 500), left(r.to_key, 500), greatest(r.seconds, 0), greatest(r.meters, 0)
  from jsonb_to_recordset(coalesce(requested_rows, '[]'::jsonb)) r(from_key text, to_key text, seconds integer, meters integer)
  where r.from_key is not null and r.to_key is not null and r.seconds is not null
  on conflict (from_key, to_key) do update set seconds = excluded.seconds, meters = excluded.meters, fetched_at = now()
$function$;

CREATE OR REPLACE FUNCTION public.save_workflow_address_check(requested_card uuid, requested_check jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
begin
  if jsonb_typeof(requested_check) is distinct from 'object'
    or requested_check ->> 'status' not in ('ok', 'outside', 'unclear') then
    raise exception 'Not an address check.' using errcode = '22023';
  end if;
  update public.workflow_cards set address_check = requested_check || jsonb_build_object('checkedAt', now())
  where id = requested_card and org_id = company;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_workflow_area(requested_area jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  outline jsonb := requested_area -> 'polygon';
begin
  if jsonb_typeof(requested_area) is distinct from 'object'
    or (requested_area ->> 'lat') is null or (requested_area ->> 'lng') is null
    or coalesce((requested_area ->> 'radiusKm')::numeric, 0) not between 5 and 300 then
    raise exception 'Pick a service area and a radius.' using errcode = '22023';
  end if;
  if outline is not null and jsonb_typeof(outline) = 'null' then
    outline := null;
  end if;
  if outline is not null and (
    jsonb_typeof(outline) <> 'array' or jsonb_array_length(outline) not between 3 and 200
    or exists (
      select 1 from jsonb_array_elements(outline) p
      where jsonb_typeof(p) <> 'array' or jsonb_array_length(p) <> 2
        or jsonb_typeof(p -> 0) <> 'number' or jsonb_typeof(p -> 1) <> 'number'
        or (p ->> 0)::numeric not between -90 and 90 or (p ->> 1)::numeric not between -180 and 180)) then
    raise exception 'The outline needs at least 3 points on the map.' using errcode = '22023';
  end if;
  update private.workflow_settings set service_area = jsonb_strip_nulls(jsonb_build_object(
      'name', left(requested_area ->> 'name', 120), 'lat', (requested_area ->> 'lat')::numeric,
      'lng', (requested_area ->> 'lng')::numeric, 'radiusKm', (requested_area ->> 'radiusKm')::numeric,
      'polygon', outline)),
    updated_by = auth.uid(), updated_at = now()
  where org_id = company;
  if not found then
    raise exception 'Save the other settings first.' using errcode = 'P0002';
  end if;
  -- Checks against the old area no longer hold.
  update public.workflow_cards set address_check = null where org_id = company and address_check is not null;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_workflow_settings(requested_prompt text, requested_skills jsonb, requested_minutes integer, requested_follow_ups integer DEFAULT NULL::integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  cleaned jsonb;
begin
  if jsonb_typeof(requested_skills) <> 'array' or jsonb_array_length(requested_skills) > 30 then
    raise exception 'Up to 30 skills.' using errcode = '22023';
  end if;
  if requested_follow_ups is not null and requested_follow_ups not between 1 and 6 then
    raise exception 'Follow-ups must be between 1 and 6.' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('title', left(btrim(s ->> 'title'), 80), 'prompt', left(btrim(s ->> 'prompt'), 4000))), '[]'::jsonb)
  into cleaned
  from jsonb_array_elements(requested_skills) s
  where nullif(btrim(s ->> 'title'), '') is not null or nullif(btrim(s ->> 'prompt'), '') is not null;
  insert into private.workflow_settings (org_id, prompt, skills, appointment_minutes, follow_up_max, updated_by, updated_at)
  values (company, left(coalesce(requested_prompt, ''), 20000), cleaned, coalesce(requested_minutes, 60),
    coalesce(requested_follow_ups, 3), auth.uid(), now())
  on conflict (org_id) do update set prompt = excluded.prompt, skills = excluded.skills,
    appointment_minutes = excluded.appointment_minutes,
    follow_up_max = coalesce(requested_follow_ups, private.workflow_settings.follow_up_max),
    updated_by = excluded.updated_by, updated_at = now();
end
$function$;

CREATE OR REPLACE FUNCTION public.save_workflow_suggestion(requested_card uuid, requested_suggestion jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
begin
  update public.workflow_cards set
    suggestion = requested_suggestion, suggested_at = now(),
    -- The AI sorts what comes in: something to book goes to New, something
    -- it can't act on to Needs you, and the rest stays in Communication.
    stage = case
      when requested_suggestion ->> 'action' = 'needs_you' and stage in ('communication', 'new', 'waiting') then 'needs_you'
      when requested_suggestion ->> 'action' in ('text', 'book', 'wait') and stage = 'communication' then 'new'
      else stage end,
    reason = case when requested_suggestion ->> 'action' = 'needs_you' and stage in ('communication', 'new', 'waiting')
      then left(requested_suggestion ->> 'reason', 500) else reason end,
    updated_at = now()
  where id = requested_card and org_id = company;
  if found then
    perform private.workflow_log(requested_card, company,
      case when requested_suggestion ->> 'action' = 'needs_you' then 'needs_you' else 'suggested' end,
      case when requested_suggestion ->> 'action' in ('needs_you', 'close')
        then coalesce(nullif(requested_suggestion ->> 'reason', ''), requested_suggestion ->> 'summary')
        else coalesce(nullif(requested_suggestion ->> 'summary', ''), requested_suggestion ->> 'reason') end);
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.save_workspace_description(requested_id uuid, requested_description text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if length(requested_description)>20000 then raise exception 'Description is too long.'; end if;
 insert into public.project_workspace(project_id,job_id,lead_id)
 select id,case when kind='job' then id end,case when kind='lead' then id end from public.project_directory where id=requested_id on conflict do nothing;
 perform 1 from public.project_workspace where project_id=requested_id and trashed_at is null for update;
 if not found then raise exception 'Project not found or in trash.'; end if;
 perform public.save_project_profile(requested_id,'description',null,null,null,null,null,requested_description);
 update public.project_workspace set description=btrim(coalesce(requested_description,'')) where project_id=requested_id;
end $function$;

CREATE OR REPLACE FUNCTION public.save_workspace_project(requested_id uuid, requested_name text, requested_contact_name text, requested_email text, requested_phone text, requested_address text, requested_description text, requested_notes text, requested_labels uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if nullif(btrim(requested_name),'') is null or length(requested_name)>200 then raise exception 'Enter a project name (up to 200 characters).'; end if;
 if length(requested_description)>10000 or cardinality(requested_labels)>30 then raise exception 'Project details exceed the limit.'; end if;
 insert into public.project_workspace(project_id,job_id,lead_id)
 select id,case when kind='job' then id end,case when kind='lead' then id end from public.project_directory where id=requested_id on conflict do nothing;
 perform 1 from public.project_workspace where project_id=requested_id and trashed_at is null for update;
 if not found then raise exception 'Project not found or in trash.'; end if;
 perform public.save_project_profile(requested_id,'contact',requested_contact_name,requested_email,requested_phone,requested_address,requested_notes,null);
 perform public.save_project_profile(requested_id,'description',null,null,null,null,null,requested_description);
 update public.project_workspace set name=btrim(requested_name),description=btrim(coalesce(requested_description,'')) where project_id=requested_id;
 delete from public.project_label_links where project_id=requested_id;
 insert into public.project_label_links(project_id,label_id) select requested_id,unnest(requested_labels) on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION public.schedule_job(requested_job uuid, requested_start date, requested_end date, requested_notify boolean DEFAULT false, requested_start_time time without time zone DEFAULT NULL::time without time zone, requested_end_time time without time zone DEFAULT NULL::time without time zone, requested_crew uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  job public.jobs%rowtype;
  new_end date := coalesce(requested_end, requested_start);
  new_start_time time := case when requested_start is not null then requested_start_time end;
  new_end_time time := case when requested_start is not null then requested_end_time end;
  previous_crew uuid;
  times_changed boolean;
begin
  select * into job from public.jobs where id = requested_job for update;
  if not found then
    raise exception 'Job not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(job.org_id) then
    raise exception 'Only managers can schedule jobs.' using errcode = '42501';
  end if;
  if requested_start is null and requested_end is not null then
    raise exception 'Choose a start date.' using errcode = '22023';
  end if;
  if requested_end < requested_start then
    raise exception 'The end date is before the start date.' using errcode = '22023';
  end if;
  if (new_start_time is null) <> (new_end_time is null) then
    raise exception 'Enter both a start and an end time.' using errcode = '22023';
  end if;
  if new_end_time <= new_start_time then
    raise exception 'The end time must be after the start time.' using errcode = '22023';
  end if;
  if requested_crew is not null
    and not exists (select 1 from public.crews where id = requested_crew and org_id = job.org_id) then
    raise exception 'Crew not found.' using errcode = 'P0002';
  end if;
  select crew_id into previous_crew from public.job_crews where job_id = requested_job;
  times_changed := job.scheduled_on is distinct from requested_start
    or job.scheduled_end_on is distinct from new_end
    or job.scheduled_start_time is distinct from new_start_time
    or job.scheduled_end_time is distinct from new_end_time;
  if (times_changed or previous_crew is distinct from requested_crew)
    and public.is_historical_job_accounting_locked(requested_job) then
    raise exception 'Jobs before June 1, 2026 are locked.' using errcode = '42501';
  end if;

  perform private.set_acting_org(job.org_id);
  update public.jobs set scheduled_on = requested_start, scheduled_end_on = new_end,
    scheduled_start_time = new_start_time, scheduled_end_time = new_end_time, updated_at = now()
  where id = requested_job;
  delete from public.pipeline_placements p
  using public.pipeline_stages s
  where p.record_id = requested_job and s.id = p.stage_id and s.record_status = 'scheduled';

  if previous_crew is distinct from requested_crew then
    if previous_crew is not null then
      perform private.set_job_assignment__unscoped(requested_job, m.employee_id, false)
      from public.crew_members m
      where m.crew_id = previous_crew
        and exists (select 1 from public.job_assignments a
          where a.job_id = requested_job and a.employee_id = m.employee_id and a.status = 'active')
        and not exists (select 1 from public.crew_members n
          where n.crew_id = requested_crew and n.employee_id = m.employee_id);
    end if;
    if requested_crew is null then
      delete from public.job_crews where job_id = requested_job;
    else
      insert into public.job_crews (job_id, crew_id, org_id)
      values (requested_job, requested_crew, job.org_id)
      on conflict (job_id) do update set crew_id = excluded.crew_id, assigned_at = now();
    end if;
  end if;
  if requested_crew is not null then
    perform private.set_job_assignment__unscoped(requested_job, m.employee_id, true)
    from public.crew_members m
    join public.org_members o on o.org_id = job.org_id and o.user_id = m.employee_id and o.is_active
    where m.crew_id = requested_crew
      and not exists (select 1 from public.job_assignments a
        where a.job_id = requested_job and a.employee_id = m.employee_id and a.status = 'active');
  end if;

  if times_changed then
    perform private.queue_schedule_messages('job', requested_job,
      coalesce(requested_notify, false) and requested_start is not null,
      job.scheduled_on is not null);
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.send_change_order(requested_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.change_orders%rowtype := private.change_order_for_manager(requested_id);
  token text := coalesce(existing.public_token, private.new_public_token());
begin
  if existing.status not in ('draft', 'sent', 'declined') then
    raise exception 'This change order is already %.', existing.status using errcode = '22023';
  end if;
  if jsonb_array_length(existing.line_items) = 0 then
    raise exception 'Add at least one line item before sending.' using errcode = '22023';
  end if;
  update public.change_orders set status = 'sent', sent_at = now(), public_token = token,
    declined_at = null, decline_reason = null, updated_at = now()
  where id = requested_id;
  return token;
end
$function$;

CREATE OR REPLACE FUNCTION public.send_document(requested_kind text, requested_id uuid, requested_channel text, requested_subject text DEFAULT ''::text, requested_body text DEFAULT ''::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid;
  project uuid;
  customer_id uuid;
  customer public.contacts%rowtype;
  token text;
begin
  if requested_kind = 'proposal' then
    select q.org_id, q.lead_id, l.contact_id into company, project, customer_id
    from public.quotes q join public.leads l on l.id = q.lead_id where q.id = requested_id;
  elsif requested_kind in ('change_order', 'invoice') then
    select d.org_id, d.job_id, j.contact_id into company, project, customer_id
    from (
      select org_id, job_id from public.change_orders where id = requested_id and requested_kind = 'change_order'
      union all
      select org_id, job_id from public.invoices where id = requested_id and requested_kind = 'invoice'
    ) d join public.jobs j on j.id = d.job_id;
  else
    raise exception 'Unknown document.' using errcode = '22023';
  end if;
  if company is null then
    raise exception 'Document not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can send documents.' using errcode = '42501';
  end if;
  if requested_channel not in ('email', 'sms', 'link') then
    raise exception 'Choose how to send it.' using errcode = '22023';
  end if;
  select * into customer from public.contacts where id = customer_id;
  if requested_channel = 'email' and nullif(btrim(customer.email), '') is null then
    raise exception 'This customer has no email address.' using errcode = '22023';
  end if;
  if requested_channel = 'sms' and nullif(btrim(customer.phone), '') is null then
    raise exception 'This customer has no phone number.' using errcode = '22023';
  end if;
  if requested_channel = 'sms' and not exists (
    select 1 from private.org_messaging where org_id = company and quo_api_key is not null and quo_from_number is not null) then
    raise exception 'Connect Quo in Settings to send texts.' using errcode = '22023';
  end if;
  if requested_channel <> 'link' and nullif(btrim(requested_body), '') is null then
    raise exception 'Write a message to send.' using errcode = '22023';
  end if;

  token := case requested_kind
    when 'proposal' then public.send_proposal(requested_id)
    when 'change_order' then public.send_change_order(requested_id)
    else public.send_invoice(requested_id) end;

  if requested_channel <> 'link' then
    insert into public.outbound_messages (
      org_id, record_id, contact_id, channel, subject, body, document_kind, document_id)
    values (company, project, customer_id, requested_channel, nullif(btrim(requested_subject), ''),
      btrim(requested_body), requested_kind, requested_id);
  end if;
  return token;
end
$function$;

CREATE OR REPLACE FUNCTION public.send_drip_test(requested_channel text, requested_subject text, requested_body text, requested_record uuid, requested_base_url text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.home_org_id();
  template text := coalesce(requested_subject, '') || ' ' || coalesce(requested_body, '');
  me public.employees%rowtype;
  address text;
  vals jsonb;
begin
  if company is null or not private.is_org_manager(company) then
    raise exception 'Only managers can send test messages.' using errcode = '42501';
  end if;
  if requested_channel is null or requested_channel not in ('email', 'sms')
    or nullif(btrim(requested_body), '') is null then
    raise exception 'Write a message to send.' using errcode = '22023';
  end if;
  if requested_record is not null and private.org_of_project(requested_record) is distinct from company then
    raise exception 'Deal or job not found.' using errcode = 'P0002';
  end if;
  select * into me from public.employees where id = auth.uid();
  address := case requested_channel
    when 'email' then coalesce(nullif(btrim(me.email), ''),
      nullif(btrim((select email from auth.users where id = auth.uid())), ''))
    else nullif(btrim(me.phone), '') end;
  if address is null then
    raise exception '%', case requested_channel
      when 'email' then 'Your account has no email address.'
      else 'Your profile has no mobile number for test texts.' end using errcode = '22023';
  end if;
  vals := case when requested_record is null
    then private.sample_placeholder_values(company, requested_base_url)
    else private.placeholder_values(requested_record, company, null, requested_base_url,
      strpos(template, '{{portal_link}}') > 0) end;
  insert into public.outbound_messages (org_id, channel, subject, body, to_override)
  values (company, requested_channel,
    case when requested_channel = 'email' then left('[Test] ' || coalesce(
      nullif(btrim(private.render_placeholders(requested_subject, vals)), ''), 'Test message'), 200) end,
    left(case when requested_channel = 'sms' then '[Test] ' else '' end
      || btrim(private.render_placeholders(requested_body, vals)), 10000),
    address);
  return address;
end
$function$;

CREATE OR REPLACE FUNCTION public.send_invoice(requested_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.invoices%rowtype := private.invoice_for_manager(requested_id);
  token text := coalesce(existing.public_token, private.new_public_token());
begin
  if existing.status = 'void' then
    raise exception 'Void invoices can''t be sent.' using errcode = '22023';
  end if;
  if jsonb_array_length(existing.line_items) = 0 then
    raise exception 'Add at least one line item before sending.' using errcode = '22023';
  end if;
  update public.invoices set status = 'sent', sent_at = now(), public_token = token, updated_at = now()
  where id = requested_id;
  return token;
end
$function$;

CREATE OR REPLACE FUNCTION public.send_proposal(requested_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.quotes%rowtype;
  token text;
begin
  select * into existing from public.quotes where id = requested_id for update;
  if not found then
    raise exception 'Proposal not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(existing.org_id) then
    raise exception 'Only managers can send proposals.' using errcode = '42501';
  end if;
  if existing.status not in ('draft', 'sent', 'declined', 'expired') then
    raise exception 'This proposal was already accepted.' using errcode = '22023';
  end if;
  if jsonb_array_length(existing.line_items) = 0 then
    raise exception 'Add at least one line item before sending.' using errcode = '22023';
  end if;
  if exists (
    select 1 from jsonb_array_elements(existing.packages) p
    where not exists (
      select 1 from jsonb_array_elements(existing.line_items) i where i ->> 'packageId' = p ->> 'id')) then
    raise exception 'Add at least one line item to each package before sending.' using errcode = '22023';
  end if;
  if private.proposal_expired(existing.org_id, existing.valid_until) then
    raise exception 'The valid-until date has passed. Choose a later date before sending.' using errcode = '22023';
  end if;
  perform private.set_acting_org(existing.org_id);
  token := coalesce(existing.public_token, private.new_public_token());
  update public.quotes set status = 'sent', sent_at = now(), public_token = token,
    declined_at = null, decline_reason = null, updated_at = now()
  where id = requested_id;
  update public.leads set status = 'proposal_sent', updated_at = now()
  where id = existing.lead_id
    and status in ('new', 'contacted', 'estimate_scheduled', 'estimated', 'lost');
  return token;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_change_order_closed(requested_id uuid, requested_action text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.change_orders%rowtype := private.change_order_for_manager(requested_id);
begin
  if requested_action = 'delete' then
    if existing.status <> 'draft' then
      raise exception 'Only unsent change orders can be deleted.' using errcode = '22023';
    end if;
    delete from public.change_orders where id = requested_id;
  elsif requested_action = 'cancel' then
    if existing.status = 'accepted' then
      raise exception 'Accepted change orders can''t be cancelled.' using errcode = '22023';
    end if;
    update public.change_orders set status = 'cancelled', updated_at = now() where id = requested_id;
  else
    raise exception 'Unknown action.' using errcode = '22023';
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_conversation_read(requested_conversation uuid, requested_read boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_org_manager((select org_id from public.conversations where id = requested_conversation)) then
    raise exception 'Only managers can update the inbox.' using errcode = '42501';
  end if;
  update public.conversations set is_unread = not coalesce(requested_read, true)
  where id = requested_conversation;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_deal_archived(requested_record uuid, requested_archived boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  deal public.leads%rowtype;
  column_id uuid;
  stage public.pipeline_stages%rowtype;
begin
  select * into deal from public.leads where id = requested_record for update;
  if not found or not private.is_org_manager(deal.org_id) then
    raise exception 'Deal not found.' using errcode = 'P0002';
  end if;
  perform private.set_acting_org(deal.org_id);

  if requested_archived then
    if deal.status = 'cancelled' then
      return;
    end if;
    if deal.status = 'won' then
      raise exception 'This deal is already a job.' using errcode = '22023';
    end if;
    -- Remember the column so the card stays there, faded, and restores to it.
    column_id := private.current_pipeline_stage(deal.id);
    if column_id is not null then
      insert into public.pipeline_placements as p (record_id, org_id, stage_id)
      values (deal.id, deal.org_id, column_id)
      on conflict (record_id) do update
        set stage_id = excluded.stage_id,
          moved_at = case when p.stage_id = excluded.stage_id then p.moved_at else now() end;
    end if;
    update public.leads set status = 'cancelled', updated_at = now() where id = deal.id;
  else
    if deal.status <> 'cancelled' then
      return;
    end if;
    select * into stage from public.pipeline_stages
    where id = coalesce(
      (select pp.stage_id from public.pipeline_placements pp where pp.record_id = deal.id),
      private.archived_deal_stage(deal.org_id, deal.pipeline_stage_raw));
    if not found then
      raise exception 'Add a column to the sales pipeline first.' using errcode = 'P0002';
    end if;
    update public.leads set status = stage.record_status, updated_at = now() where id = deal.id;
    insert into public.pipeline_placements as p (record_id, org_id, stage_id)
    values (deal.id, deal.org_id, stage.id)
    on conflict (record_id) do update
      set stage_id = excluded.stage_id, moved_at = now(), moved_by = auth.uid();
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_deal_customer_language(requested_lead uuid, requested_language text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  source_lead public.leads%rowtype;
begin
  select * into source_lead from public.leads where id = requested_lead;
  if not found then
    raise exception 'Deal not found.' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(source_lead.org_id) then
    raise exception 'Only managers can change the customer''s language.' using errcode = '42501';
  end if;
  if requested_language is not null and requested_language not in ('en', 'fr') then
    raise exception 'Choose English or French.' using errcode = '22023';
  end if;
  perform private.set_acting_org(source_lead.org_id);
  update public.contacts set preferred_language = requested_language, updated_at = now()
  where id = source_lead.contact_id and preferred_language is distinct from requested_language;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_deal_drips_paused(requested_record uuid, requested_paused boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.require_project_manager(requested_record);
  was_paused boolean;
  enrollment public.drip_enrollments%rowtype;
begin
  if requested_paused is null then
    raise exception 'Choose whether drips are paused.' using errcode = '22023';
  end if;
  select drips_paused into was_paused from public.deal_settings where record_id = requested_record for update;
  insert into public.deal_settings as d (record_id, org_id, drips_paused)
  values (requested_record, company, requested_paused)
  on conflict (record_id) do update set drips_paused = excluded.drips_paused, updated_at = now();

  if requested_paused then
    update public.outbound_messages set status = 'cancelled', error = 'Drips paused for this deal.'
    where record_id = requested_record and status = 'queued' and drip_step_id is not null;
    return;
  end if;
  if not coalesce(was_paused, false) then
    return;
  end if;

  select * into enrollment from public.drip_enrollments
  where record_id = requested_record and left_at is null
  order by entered_at desc limit 1
  for update;
  if not found or enrollment.stage_id is distinct from private.current_pipeline_stage(requested_record) then
    perform private.sync_drips(requested_record);
    return;
  end if;
  insert into public.outbound_messages (
    org_id, record_id, contact_id, enrollment_id, drip_step_id, channel, subject, body,
    scheduled_for, created_by)
  select company, requested_record,
    coalesce((select contact_id from public.leads where id = requested_record),
      (select contact_id from public.jobs where id = requested_record)),
    enrollment.id, s.id, s.channel, s.subject, s.body,
    enrollment.entered_at + make_interval(mins => s.delay_minutes), null
  from public.drip_steps s
  join public.pipeline_stages ps on ps.id = s.stage_id and ps.drips_enabled
  where s.stage_id = enrollment.stage_id and s.is_enabled
    and enrollment.entered_at + make_interval(mins => s.delay_minutes) > now()
    and not exists (
      select 1 from public.outbound_messages m
      where m.enrollment_id = enrollment.id and m.drip_step_id = s.id and m.status <> 'cancelled');
end
$function$;

CREATE OR REPLACE FUNCTION public.set_deal_settings(requested_record uuid, requested_salesperson uuid, requested_project_manager uuid, requested_drips_paused boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.require_project_manager(requested_record);
begin
  if exists (
    select 1 from unnest(array[requested_salesperson, requested_project_manager]) person
    where person is not null and not exists (
      select 1 from public.org_members
      where org_id = company and user_id = person and is_active)) then
    raise exception 'Choose someone on your team.' using errcode = '22023';
  end if;
  insert into public.deal_settings as d (record_id, org_id, salesperson_id, project_manager_id, drips_paused)
  values (requested_record, company, requested_salesperson, requested_project_manager,
    coalesce(requested_drips_paused, false))
  on conflict (record_id) do update set
    salesperson_id = excluded.salesperson_id, project_manager_id = excluded.project_manager_id,
    drips_paused = excluded.drips_paused, updated_at = now();
  if requested_drips_paused then
    update public.outbound_messages set status = 'cancelled', error = 'Drips paused for this deal.'
    where record_id = requested_record and status = 'queued' and drip_step_id is not null;
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_invoice_closed(requested_id uuid, requested_action text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  existing public.invoices%rowtype := private.invoice_for_manager(requested_id);
  has_payments boolean := exists (select 1 from public.invoice_payments where invoice_id = requested_id);
begin
  if requested_action = 'delete' then
    if existing.status <> 'draft' or has_payments then
      raise exception 'Only unsent invoices without payments can be deleted.' using errcode = '22023';
    end if;
    delete from public.invoices where id = requested_id;
  elsif requested_action = 'void' then
    if has_payments then
      raise exception 'Remove the payments before voiding this invoice.' using errcode = '22023';
    end if;
    update public.invoices set status = 'void', updated_at = now() where id = requested_id;
  else
    raise exception 'Unknown action.' using errcode = '22023';
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_job_assignment(requested_job_id uuid, requested_employee_id uuid, requested_active boolean)
 RETURNS job_assignments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  job_org uuid := (select org_id from public.jobs where id = requested_job_id);
begin
  if job_org is not null and not exists (
    select 1 from public.org_members where org_id = job_org and user_id = requested_employee_id
  ) then
    raise exception 'That person is not on this company''s team.' using errcode = '22023';
  end if;
  perform private.set_acting_org(job_org);
  return private.set_job_assignment__unscoped(requested_job_id, requested_employee_id, requested_active);
end
$function$;

CREATE OR REPLACE FUNCTION public.set_job_description(requested_job_id uuid, requested_body text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := private.org_of_project(requested_job_id);
  body text := btrim(coalesce(requested_body, ''));
begin
  if company is null then
    raise exception 'Project not found' using errcode = 'P0002';
  end if;
  if not private.is_org_manager(company) then
    raise exception 'Only managers can edit descriptions.' using errcode = '42501';
  end if;
  perform public.save_workspace_description(requested_job_id, body);
  return body;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_job_status(requested_job_id uuid, requested_status text)
 RETURNS jobs
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org((select org_id from public.jobs where id = requested_job_id));
  return private.set_job_status__unscoped(requested_job_id, requested_status);
end
$function$;

CREATE OR REPLACE FUNCTION public.set_job_task_status(requested_task_id uuid, requested_status text)
 RETURNS job_tasks
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org((select org_id from public.job_tasks where id = requested_task_id));
  return private.set_job_task_status__unscoped(requested_task_id, requested_status);
end
$function$;

CREATE OR REPLACE FUNCTION public.set_my_calendar_sync(requested_appointments boolean, requested_jobs boolean, requested_blocks_everyone boolean DEFAULT NULL::boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if requested_blocks_everyone and not private.is_org_manager(private.web_org_id()) then
    raise exception 'Only managers can make their calendar block everyone''s times.' using errcode = '42501';
  end if;
  update private.calendar_connections set sync_appointments = coalesce(requested_appointments, sync_appointments),
    sync_jobs = coalesce(requested_jobs, sync_jobs),
    blocks_everyone = coalesce(requested_blocks_everyone, blocks_everyone), updated_at = now()
  where user_id = auth.uid() and status <> 'disconnecting';
  if not found then
    raise exception 'Connect Google Calendar first.' using errcode = 'P0002';
  end if;
  perform private.backfill_calendar(auth.uid());
end
$function$;

CREATE OR REPLACE FUNCTION public.set_photo_trash(requested_project_id uuid, requested_media_id uuid, requested_trashed boolean, expected_revision text, requested_revision uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select private.set_photo_trash(requested_project_id,requested_media_id,
    requested_trashed,expected_revision,requested_revision);
$function$;

CREATE OR REPLACE FUNCTION public.set_portal_language(requested_token text, requested_language text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  person public.contacts%rowtype;
begin
  person := private.portal_contact(requested_token);
  if person.id is null or requested_language is null or requested_language not in ('en', 'fr') then
    return;
  end if;
  if person.preferred_language is distinct from requested_language then
    perform set_config('serviceflow.org_id', person.org_id::text, true);
    update public.contacts set preferred_language = requested_language, updated_at = now() where id = person.id;
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_project_cover(requested_project uuid, requested_media uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if not private.is_manager() then raise exception 'Only active managers can change the project cover.' using errcode='42501'; end if;
  insert into public.project_workspace(project_id,job_id,lead_id)
  select id,case when kind='job' then id end,case when kind='lead' then id end
  from public.project_directory where id=requested_project on conflict do nothing;
  perform 1 from public.project_workspace where project_id=requested_project and trashed_at is null for update;
  if not found then raise exception 'Project not found or in trash.'; end if;
  update public.project_workspace set cover_media_id=requested_media where project_id=requested_project;
end $function$;

CREATE OR REPLACE FUNCTION public.set_project_labels(requested_id uuid, requested_labels uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 if not private.is_manager() then
  raise exception 'Only managers can change project labels.';
 end if;
 if requested_labels is null or cardinality(requested_labels)>30 then raise exception 'Choose up to 30 labels.'; end if;
 insert into public.project_workspace(project_id,job_id,lead_id)
 select id,case when kind='job' then id end,case when kind='lead' then id end from public.project_directory where id=requested_id
 on conflict(project_id) do nothing;
 perform 1 from public.project_workspace where project_id=requested_id and trashed_at is null for update;
 if not found then raise exception 'Project not found or in trash.'; end if;
 delete from public.project_label_links where project_id=requested_id and not(label_id=any(requested_labels));
 insert into public.project_label_links(project_id,label_id) select requested_id,unnest(requested_labels) on conflict do nothing;
end $function$;

CREATE OR REPLACE FUNCTION public.set_project_lifecycle(requested_id uuid, requested_action text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare current_row public.project_workspace;
begin
 insert into public.project_workspace(project_id,job_id,lead_id)
 select id,case when kind='job' then id end,case when kind='lead' then id end from public.project_directory where id=requested_id
 on conflict(project_id) do nothing;
 select * into current_row from public.project_workspace where project_id=requested_id for update;
 if not found then raise exception 'Project not found.'; end if;
 if requested_action='archive' and current_row.trashed_at is null then
  update public.project_workspace set archived_at=coalesce(archived_at,now()) where project_id=requested_id;
 elsif requested_action='unarchive' and current_row.trashed_at is null then
  update public.project_workspace set archived_at=null where project_id=requested_id;
 elsif requested_action='trash' and current_row.archived_at is not null then
  update public.project_workspace set trashed_at=coalesce(trashed_at,now()) where project_id=requested_id;
 elsif requested_action='restore' and current_row.trashed_at>now()-interval '90 days' then
  update public.project_workspace set trashed_at=null where project_id=requested_id;
 else raise exception 'Archive before deleting. Trashed projects can be restored for 90 days.';
 end if;
end $function$;

CREATE OR REPLACE FUNCTION public.set_proposal_company_documents(requested_id uuid, requested_include boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not private.is_org_manager((select org_id from public.quotes where id = requested_id)) then
    raise exception 'Only managers can edit proposals.' using errcode = '42501';
  end if;
  update public.quotes set include_company_documents = coalesce(requested_include, true), updated_at = now()
  where id = requested_id;
end
$function$;

CREATE OR REPLACE FUNCTION public.set_stage_drips(requested_stage uuid, requested_enabled boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  stage public.pipeline_stages%rowtype;
begin
  select * into stage from public.pipeline_stages where id = requested_stage for update;
  if not found or not private.is_org_manager(stage.org_id) then
    raise exception 'Only managers can edit drips.' using errcode = '42501';
  end if;
  update public.pipeline_stages set drips_enabled = requested_enabled, updated_at = now()
  where id = requested_stage;
  if not requested_enabled then
    update public.outbound_messages m set status = 'cancelled', error = 'Drips turned off for this stage.'
    from public.drip_enrollments e
    where m.enrollment_id = e.id and e.stage_id = requested_stage and m.status = 'queued';
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.skip_queued_message(requested_message uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  message public.outbound_messages%rowtype;
begin
  select * into message from public.outbound_messages where id = requested_message for update;
  if not found or not private.is_org_manager(message.org_id) then
    raise exception 'Only managers can change messages.' using errcode = '42501';
  end if;
  if message.status <> 'queued' then
    raise exception 'This message is no longer queued.' using errcode = '22023';
  end if;
  update public.outbound_messages set status = 'skipped',
    error = 'Skipped by ' || coalesce((select nullif(btrim(full_name), '') from public.employees where id = auth.uid()), 'staff') || '.'
  where id = requested_message;
end
$function$;

CREATE OR REPLACE FUNCTION public.start_quo_sync(requested_org uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
  update private.org_messaging set
    quo_sync_since = case when quo_sync_status = 'done' then quo_sync_started_at - interval '10 minutes' end,
    quo_sync_status = 'running',
    quo_sync_cursor = null,
    quo_sync_started_at = now(),
    quo_sync_finished_at = null,
    quo_sync_error = null,
    quo_sync_lease_until = null,
    quo_synced_conversations = 0
  where org_id = requested_org and quo_api_key is not null and quo_sync_status is distinct from 'running'
$function$;

CREATE OR REPLACE FUNCTION public.stripe_checkout_context(requested_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  target public.invoices%rowtype;
  settings private.org_stripe%rowtype;
begin
  if requested_token is null or char_length(requested_token) < 12 then
    return null;
  end if;
  select * into target from private.payable_invoice(requested_token);
  if target.id is null then
    return null;
  end if;
  select * into settings from private.org_stripe where org_id = target.org_id;
  if not coalesce(settings.accept_cards, false) then
    return jsonb_build_object('payable', false, 'reason', 'off');
  end if;
  return private.payment_offer(target, settings.card_fee_percent) || (
    select jsonb_build_object(
      'orgId', target.org_id, 'invoiceId', target.id, 'jobId', target.job_id,
      'returnPath', case when target.public_token = requested_token then '/i/' else '/p/' end || requested_token,
      'secretKey', settings.secret_key,
      'companyName', o.name,
      'customerEmail', nullif(btrim(c.email), ''))
    from public.jobs j
    join public.organizations o on o.id = j.org_id
    left join public.contacts c on c.id = j.contact_id
    where j.id = target.job_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.stripe_webhook_secret(requested_org uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select webhook_secret from private.org_stripe where org_id = requested_org
$function$;

CREATE OR REPLACE FUNCTION public.touch_project_label()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
 new.updated_at := now();
 return new;
end $function$;

CREATE OR REPLACE FUNCTION public.update_customer_contact(contact_id uuid, expected_updated_at timestamp with time zone, contact_name text, contact_email text, contact_phone text, contact_address text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform private.set_acting_org((select c.org_id from public.contacts c where c.id = contact_id));
  return private.update_customer_contact__unscoped(
    contact_id, expected_updated_at, contact_name, contact_email, contact_phone, contact_address);
end
$function$;

CREATE OR REPLACE FUNCTION public.validate_project_cover()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if new.cover_media_id is null then return new; end if;
  if new.trashed_at is not null or not exists (
    select 1 from public.job_media m where m.id=new.cover_media_id
      and coalesce(m.job_id,m.lead_id)=new.project_id
      and m.media_type='image' and m.source_metadata->>'photo_trashed_at' is null
  ) then raise exception 'Choose an available photo from this project.'; end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.view_customer_portal(requested_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  person public.contacts%rowtype;
  lead_ids uuid[];
  job_ids uuid[];
begin
  person := private.portal_contact(requested_token);
  if person.id is null then
    return null;
  end if;
  select coalesce(array_agg(id), '{}') into lead_ids from public.leads
  where contact_id = person.id and org_id = person.org_id;
  select coalesce(array_agg(id), '{}') into job_ids from public.jobs
  where org_id = person.org_id and (contact_id = person.id or lead_id = any(lead_ids));

  return jsonb_build_object(
    'company', private.public_company(person.org_id)
      || jsonb_build_object('timezone', (select timezone from public.organizations where id = person.org_id)),
    'customer', jsonb_build_object('name', person.name, 'email', person.email, 'phone', person.phone,
      'language', person.preferred_language),
    'proposals', coalesce((
      select jsonb_agg(jsonb_build_object('name', q.name, 'status', q.status, 'totalCents', t.total_cents,
          'sentAt', q.sent_at, 'token', q.public_token, 'address', l.address)
        order by coalesce(q.sent_at, q.created_at) desc)
      from public.quotes q
      join public.leads l on l.id = q.lead_id
      cross join lateral private.line_item_totals(q.line_items, q.tax_rate_percent, q.discount_percent, q.discount_cents) t
      where q.lead_id = any(lead_ids) and q.public_token is not null
        and q.status in ('sent', 'accepted', 'declined', 'expired')), '[]'::jsonb),
    'changeOrders', coalesce((
      select jsonb_agg(jsonb_build_object('number', co.number, 'name', co.name, 'status', co.status,
          'totalCents', t.total_cents, 'sentAt', co.sent_at, 'token', co.public_token)
        order by coalesce(co.sent_at, co.created_at) desc)
      from public.change_orders co
      cross join lateral private.line_item_totals(co.line_items, co.tax_rate_percent) t
      where co.job_id = any(job_ids) and co.public_token is not null and co.status <> 'draft'), '[]'::jsonb),
    'invoices', coalesce((
      select jsonb_agg(jsonb_build_object('number', i.number, 'name', i.name,
          'status', private.invoice_state(i.status, i.amount_cents, paid.cents, i.due_on),
          'totalCents', i.amount_cents, 'balanceCents', i.amount_cents - paid.cents,
          'dueOn', i.due_on, 'sentAt', coalesce(i.sent_at, i.issued_on::timestamptz), 'token', i.public_token)
        order by i.issued_on desc, i.number desc)
      from public.invoices i
      cross join lateral (select coalesce(sum(p.amount_cents), 0)::bigint as cents
        from public.invoice_payments p where p.invoice_id = i.id) paid
      where i.job_id = any(job_ids) and i.public_token is not null and i.status <> 'draft'), '[]'::jsonb),
    'appointments', coalesce((
      select jsonb_agg(jsonb_build_object('kind', a.kind, 'startsAt', a.starts_at, 'endsAt', a.ends_at,
          'location', a.location) order by a.starts_at)
      from (select * from public.appointments
        where project_id = any(lead_ids || job_ids) and org_id = person.org_id
          and status = 'scheduled' and ends_at > now()
        order by starts_at limit 10) a), '[]'::jsonb),
    'projects', coalesce((
      select jsonb_agg(jsonb_build_object('startOn', j.scheduled_on, 'endOn', j.scheduled_end_on,
          'address', coalesce(j.formatted_address, j.address_line_1)) order by j.scheduled_on)
      from public.jobs j
      where j.id = any(job_ids) and j.status in ('scheduled', 'active') and j.archived_at is null
        and j.scheduled_on is not null and coalesce(j.scheduled_end_on, j.scheduled_on) >= current_date), '[]'::jsonb),
    'requests', coalesce((
      select jsonb_agg(jsonb_build_object('createdAt', r.created_at, 'preferredTimes', r.preferred_times,
          'note', r.note) order by r.created_at desc)
      from (select * from public.appointment_requests
        where contact_id = person.id and created_at > now() - interval '60 days'
        order by created_at desc limit 5) r), '[]'::jsonb),
    'preferences', jsonb_build_object(
      'email', private.portal_channel_mode(person.id, 'email'),
      'sms', private.portal_channel_mode(person.id, 'sms')));
end
$function$;

CREATE OR REPLACE FUNCTION public.view_public_change_order(requested_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_order public.change_orders%rowtype;
  sums record;
begin
  if requested_token is null or char_length(requested_token) < 12 then
    return null;
  end if;
  select * into found_order from public.change_orders where public_token = requested_token;
  if not found then
    return null;
  end if;
  if found_order.status = 'sent' and found_order.viewed_at is null and not private.is_org_member(found_order.org_id) then
    update public.change_orders set viewed_at = now() where id = found_order.id;
  end if;
  select * into sums from private.line_item_totals(found_order.line_items, found_order.tax_rate_percent);
  return (
    select jsonb_build_object(
      'kind', 'change_order', 'number', found_order.number::text,
      'name', found_order.name, 'status', found_order.status,
      'items', found_order.line_items, 'taxRatePercent', found_order.tax_rate_percent,
      'subtotalCents', sums.subtotal_cents, 'taxCents', sums.tax_cents, 'totalCents', sums.total_cents,
      'intro', found_order.intro, 'terms', null, 'sentAt', found_order.sent_at,
      'signedName', found_order.signed_name, 'signedAt', found_order.signed_at, 'signatureImage', found_order.signature_image,
      'declinedAt', found_order.declined_at,
      'customer', jsonb_build_object('name', c.name, 'email', c.email, 'phone', c.phone,
        'address', coalesce(j.formatted_address, j.address_line_1)),
      'company', private.public_company(found_order.org_id),
      'assets', private.public_assets(found_order.id),
      'portalToken', private.document_portal_token(c.id),
      'companyDocuments', '[]'::jsonb)
    from public.jobs j
    join public.contacts c on c.id = j.contact_id
    where j.id = found_order.job_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.view_public_document_language(requested_kind text, requested_token text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select c.preferred_language
  from public.contacts c
  where char_length(requested_token) >= 12
    and c.id = case requested_kind
      when 'proposal' then (
        select l.contact_id from public.quotes q join public.leads l on l.id = q.lead_id
        where q.public_token = requested_token)
      when 'change_order' then (
        select j.contact_id from public.change_orders d join public.jobs j on j.id = d.job_id
        where d.public_token = requested_token)
      when 'invoice' then (
        select j.contact_id from public.invoices d join public.jobs j on j.id = d.job_id
        where d.public_token = requested_token)
    end
$function$;

CREATE OR REPLACE FUNCTION public.view_public_invoice(requested_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_invoice public.invoices%rowtype;
  sums record;
  paid bigint;
begin
  if requested_token is null or char_length(requested_token) < 12 then
    return null;
  end if;
  select * into found_invoice from public.invoices
  where public_token = requested_token and status <> 'draft';
  if not found then
    return null;
  end if;
  if found_invoice.viewed_at is null and not private.is_org_member(found_invoice.org_id) then
    update public.invoices set viewed_at = now() where id = found_invoice.id;
  end if;
  select * into sums from private.line_item_totals(found_invoice.line_items, found_invoice.tax_rate_percent);
  paid := (select coalesce(sum(amount_cents), 0) from public.invoice_payments where invoice_id = found_invoice.id);
  return (
    select jsonb_build_object(
      'kind', 'invoice', 'number', found_invoice.number::text,
      'name', found_invoice.name,
      'status', private.invoice_state(found_invoice.status, found_invoice.amount_cents, paid, found_invoice.due_on),
      'items', found_invoice.line_items, 'taxRatePercent', found_invoice.tax_rate_percent,
      'subtotalCents', sums.subtotal_cents, 'taxCents', sums.tax_cents, 'totalCents', sums.total_cents,
      'paidCents', paid, 'balanceCents', found_invoice.amount_cents - paid,
      'dueOn', found_invoice.due_on, 'intro', found_invoice.notes, 'terms', null,
      'sentAt', coalesce(found_invoice.sent_at, found_invoice.issued_on::timestamptz),
      'customer', jsonb_build_object('name', c.name, 'email', c.email, 'phone', c.phone,
        'address', coalesce(j.formatted_address, j.address_line_1)),
      'company', private.public_company(found_invoice.org_id),
      'assets', private.public_assets(found_invoice.id),
      'portalToken', private.document_portal_token(c.id),
      'invoiceKind', found_invoice.kind, 'issuedOn', found_invoice.issued_on,
      'payments', coalesce((
        select jsonb_agg(jsonb_build_object('id', p.id, 'amountCents', p.amount_cents, 'paidOn', p.paid_on,
            'method', p.method, 'reference', case when p.source = 'manual' then p.reference end)
          order by p.paid_on, p.created_at)
        from public.invoice_payments p where p.invoice_id = found_invoice.id), '[]'::jsonb),
      'companyDocuments', '[]'::jsonb)
    from public.jobs j
    join public.contacts c on c.id = j.contact_id
    where j.id = found_invoice.job_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.view_public_proposal(requested_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  found_quote public.quotes%rowtype;
begin
  if requested_token is null or char_length(requested_token) < 12 then
    return null;
  end if;
  select * into found_quote from public.quotes where public_token = requested_token;
  if not found then
    return null;
  end if;
  if found_quote.status = 'sent' and found_quote.viewed_at is null and not private.is_org_member(found_quote.org_id) then
    update public.quotes set viewed_at = now() where id = found_quote.id;
  end if;
  return private.proposal_document(found_quote, true);
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(x.card order by x.activity_at desc)
    from (
      select w.activity_at, jsonb_build_object(
        'id', w.id, 'stage', w.stage, 'kind', w.kind, 'leadId', w.lead_id,
        'name', coalesce(nullif(btrim(c.name), ''), c.phone, cv.handle, 'Unknown'),
        'phone', coalesce(c.phone, cv.handle),
        'address', coalesce(nullif(btrim(d.address), ''), l.address),
        'source', l.source,
        'reason', w.reason,
        'activityAt', w.activity_at,
        'followUpAt', case when w.stage = 'waiting' then w.follow_up_at end,
        'suggestion', case when w.suggestion is null then null
          else jsonb_build_object('action', w.suggestion ->> 'action', 'summary', w.suggestion ->> 'summary') end,
        'latest', coalesce(
          (select private.stored_message_preview(m) from public.conversation_messages m
            where m.conversation_id = any(private.workflow_conversations(w)) and m.direction = 'inbound'
            order by m.received_at desc limit 1),
          (select left(n.body, 200) from public.project_notes n where n.project_id = w.lead_id order by n.created_at limit 1)),
        'appointment', (select jsonb_build_object('startsAt', a.starts_at,
            'with', coalesce(nullif(btrim(e.full_name), ''), e.email))
          from public.appointments a left join public.employees e on e.id = a.assigned_to
          where a.project_id = w.lead_id and a.status = 'scheduled'
          order by a.starts_at desc limit 1)
      ) as card
      from public.workflow_cards w
      left join public.leads l on l.id = w.lead_id
      left join public.conversations cv on cv.id = w.conversation_id
      left join public.contacts c on c.id = coalesce(l.contact_id, cv.contact_id)
      left join public.project_directory d on d.id = w.lead_id
      where w.org_id = company
        and (w.stage in ('communication', 'new', 'waiting', 'needs_you') or w.updated_at > now() - interval '14 days')
      order by w.activity_at desc
      limit 300) x), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_book(requested_card uuid, requested_person uuid, requested_starts_at timestamp with time zone, requested_name text DEFAULT NULL::text, requested_address text DEFAULT NULL::text, requested_email text DEFAULT NULL::text, requested_request text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  booked jsonb;
  minutes integer := coalesce((select appointment_minutes from private.workflow_settings where org_id = company), 60);
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, true);
  booked := public.agent_book_estimate(company, card.lead_id, requested_person, requested_starts_at, minutes);
  update public.appointments set created_by = auth.uid(), notes = 'Booked from Appointment workflows.'
  where id = (booked ->> 'appointmentId')::uuid;
  update public.workflow_cards set stage = 'booked', suggestion = null, suggested_at = null, reason = null, updated_at = now()
  where id = card.id;
  perform private.workflow_log(card.id, company, 'booked', (booked ->> 'when') || ' with ' || (booked ->> 'with'));
  return booked;
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_card(requested_card uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  deal public.leads%rowtype;
  settings private.workflow_settings%rowtype;
  zone text;
  threads uuid[];
  person uuid;
  deal_ids uuid[];
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  select * into deal from public.leads where id = card.lead_id;
  -- A returning customer writing in has a contact but no lead on the card yet.
  person := coalesce(deal.contact_id, (select cv.contact_id from public.conversations cv where cv.id = card.conversation_id));
  select * into settings from private.workflow_settings where org_id = company;
  zone := coalesce((select timezone from public.organizations where id = company), 'America/Toronto');
  threads := private.workflow_conversations(card);
  -- Every deal this person has (or just the card's), for their history.
  deal_ids := array(
    select l.id from public.leads l
    where l.org_id = company and (l.id = card.lead_id or (person is not null and l.contact_id = person)));
  return (
    select jsonb_build_object(
      'id', card.id, 'stage', card.stage, 'kind', card.kind, 'reason', card.reason,
      'leadId', card.lead_id, 'conversationId', card.conversation_id,
      'name', coalesce(nullif(btrim(c.name), ''), null),
      'phone', coalesce(c.phone, cv.handle), 'email', c.email,
      'address', coalesce(nullif(btrim(d.address), ''), deal.address,
        (select nullif(btrim(l.address), '') from public.leads l where l.contact_id = person order by l.created_at desc limit 1)),
      'source', deal.source, 'leadStatus', deal.status,
      'optedOut', exists (select 1 from public.message_opt_outs o where o.contact_id = person and o.channel = 'sms'),
      'timezone', zone,
      'now', to_char(now() at time zone zone, 'FMDay, FMMonth FMDD, YYYY "at" FMHH12:MI AM'),
      'notes', coalesce((select jsonb_agg(n.body order by n.created_at) from public.project_notes n
        where n.project_id = card.lead_id), '[]'::jsonb),
      'messages', coalesce((
        select jsonb_agg(jsonb_build_object('direction', m.direction, 'channel', m.channel, 'text', m.text,
            'subject', m.subject, 'by', m.sender, 'ai', m.from_agent, 'at', m.happened_at,
            'callId', m.call_id, 'call', m.call, 'attachments', m.attachments, 'scheduled', m.scheduled)
          order by m.happened_at)
        from (
          select * from (
            select 'outbound' as direction, o.channel,
              private.fill_placeholders(o.body, oc.name, org.name, org.phone) as text,
              nullif(btrim(private.fill_placeholders(o.subject, oc.name, org.name, org.phone)), '') as subject,
              coalesce(o.sent_at, o.scheduled_for, o.created_at) as happened_at,
              (select nullif(btrim(e.full_name), '') from public.employees e where e.id = o.created_by) as sender,
              o.sent_by_agent as from_agent, null::text as call_id, null::jsonb as call,
              '[]'::jsonb as attachments,
              -- Not sent yet and not due yet: a reminder waiting for its time.
              (o.sent_at is null and o.status = 'queued' and o.scheduled_for > now()) as scheduled
            from public.outbound_messages o
            left join public.contacts oc on oc.id = o.contact_id
            left join public.organizations org on org.id = o.org_id
            where o.org_id = company and o.status not in ('cancelled', 'skipped')
              and (o.conversation_id = any(threads) or (person is not null and o.contact_id = person))
            union all
            select cm.direction, cm.channel, private.agent_message_text(cm.channel, cm.direction, cm.body, cm.call),
              nullif(btrim(cm.subject), ''), cm.received_at, null, false,
              case when cm.channel = 'call' then cm.provider_message_id end,
              case when cm.channel = 'call' then jsonb_strip_nulls(jsonb_build_object(
                'answered', coalesce((cm.call ->> 'answered')::boolean, false),
                'seconds', (cm.call ->> 'duration')::integer,
                'notes', cm.call ->> 'notesStatus',
                'summary', cm.call -> 'summary', 'nextSteps', cm.call -> 'nextSteps',
                'transcript', cm.call ->> 'transcript')) end,
              -- Provider links ready to open (a Quo picture message's photos).
              coalesce((
                select jsonb_agg(jsonb_build_object('url', a ->> 'url', 'name', a ->> 'name', 'contentType', a ->> 'contentType'))
                from jsonb_array_elements(case when jsonb_typeof(cm.attachments) = 'array' then cm.attachments else '[]'::jsonb end) a
                where nullif(btrim(a ->> 'url'), '') is not null), '[]'::jsonb),
              false
            from public.conversation_messages cm where cm.conversation_id = any(threads)
          ) everything
          order by happened_at desc
          limit 100) m), '[]'::jsonb),
      'events', coalesce((
        select jsonb_agg(jsonb_build_object('kind', v.kind, 'summary', v.summary, 'at', v.created_at,
            'by', (select nullif(btrim(e.full_name), '') from public.employees e where e.id = v.actor)) order by v.created_at)
        from public.workflow_events v where v.card_id = card.id), '[]'::jsonb),
      'createdAt', card.created_at,
      'appointments', coalesce((
        select jsonb_agg(jsonb_build_object('startsAt', a.starts_at, 'with', coalesce(nullif(btrim(e.full_name), ''), e.email))
          order by a.starts_at)
        from public.appointments a left join public.employees e on e.id = a.assigned_to
        where a.project_id = any(deal_ids) and a.status = 'scheduled'), '[]'::jsonb),
      -- What this person has done with us, so the AI (and the manager) know
      -- whether there's still an estimate to book.
      'history', jsonb_build_object(
        'deals', coalesce((
          select jsonb_agg(jsonb_build_object('id', l.id, 'status', l.status, 'createdAt', l.created_at,
              'address', nullif(btrim(l.address), ''),
              'thisCard', l.id is not distinct from card.lead_id) order by l.created_at desc)
          from (select * from public.leads where id = any(deal_ids) order by created_at desc limit 10) l), '[]'::jsonb),
        'proposals', coalesce((
          select jsonb_agg(jsonb_build_object('dealId', q.lead_id, 'name', q.name, 'status', q.status,
              'amountCents', q.amount_cents, 'sentAt', q.sent_at, 'acceptedAt', q.accepted_at, 'declinedAt', q.declined_at)
            order by coalesce(q.accepted_at, q.sent_at, q.created_at) desc)
          from (select * from public.quotes where org_id = company and lead_id = any(deal_ids)
              and status not in ('draft', 'superseded') order by coalesce(accepted_at, sent_at, created_at) desc limit 10) q), '[]'::jsonb),
        'jobs', coalesce((
          select jsonb_agg(jsonb_build_object('id', j.id, 'name', j.name, 'status', j.status, 'amountCents', j.contract_amount_cents,
              'scheduledOn', j.scheduled_on, 'completedOn', j.completed_on, 'address', nullif(btrim(j.formatted_address), ''))
            order by j.created_at desc)
          from (select * from public.jobs where org_id = company
              and (lead_id = any(deal_ids) or (person is not null and contact_id = person))
              order by created_at desc limit 10) j), '[]'::jsonb),
        'pastVisits', coalesce((
          select jsonb_agg(jsonb_build_object('startsAt', a.starts_at, 'status', a.status) order by a.starts_at desc)
          from (select * from public.appointments where project_id = any(deal_ids)
              and (status <> 'scheduled' or starts_at < now()) order by starts_at desc limit 10) a), '[]'::jsonb)),
      'offered', card.offered,
      'addressCheck', card.address_check,
      'held', coalesce((
        select jsonb_agg(jsonb_build_object('personId', t ->> 'personId', 'startsAt', t ->> 'startsAt',
            'for', coalesce(nullif(btrim(hc.name), ''), 'another customer'),
            'address', coalesce(other.address_check ->> 'formatted', nullif(btrim(hl.address), ''))))
        from public.workflow_cards other
        cross join lateral jsonb_array_elements(other.offered) t
        left join public.leads hl on hl.id = other.lead_id
        left join public.conversations hv on hv.id = other.conversation_id
        left join public.contacts hc on hc.id = coalesce(hl.contact_id, hv.contact_id)
        where other.org_id = card.org_id and other.id <> card.id
          and other.stage not in ('booked', 'closed')
          and (t ->> 'startsAt')::timestamptz > now()
          and coalesce((t ->> 'sentAt')::timestamptz, other.updated_at) > now() - interval '24 hours'), '[]'::jsonb),
      'followUpAt', card.follow_up_at,
      'unanswered', private.workflow_unanswered(card),
      'followUpMax', coalesce(settings.follow_up_max, 3),
      'settings', jsonb_build_object('prompt', coalesce(settings.prompt, ''), 'skills', coalesce(settings.skills, '[]'::jsonb),
        'minutes', coalesce(settings.appointment_minutes, 60), 'area', settings.service_area),
      'people', public.workflow_people(),
      'suggestion', card.suggestion, 'suggestedAt', card.suggested_at)
    from (select 1) one
    left join public.contacts c on c.id = person
    left join public.project_directory d on d.id = card.lead_id
    left join public.conversations cv on cv.id = card.conversation_id);
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_move(requested_card uuid, requested_stage text, requested_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
begin
  if requested_stage not in ('new', 'waiting', 'needs_you', 'closed') then
    raise exception 'Unknown column.' using errcode = '22023';
  end if;
  update public.workflow_cards set
    stage = requested_stage,
    reason = case when requested_stage in ('needs_you', 'closed') then left(nullif(btrim(requested_reason), ''), 500) end,
    follow_up_at = case when requested_stage = 'waiting' then private.workflow_follow_up_time(company, suggestion) end,
    suggestion = case when requested_stage = 'new' then null else suggestion end,
    suggested_at = case when requested_stage = 'new' then null else suggested_at end,
    updated_at = now()
  where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  perform private.workflow_log(requested_card, company,
    case requested_stage when 'needs_you' then 'taken' when 'closed' then 'closed' else 'reopened' end,
    nullif(btrim(requested_reason), ''));
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_people()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', t.user_id, 'name', coalesce(nullif(btrim(e.full_name), ''), e.email),
      'calendar', cc.google_email, 'connected', coalesce(cc.status = 'connected', false),
      'calendarError', cc.status = 'error') order by e.full_name)
    from private.team_availability t
    join public.org_members m on m.org_id = t.org_id and m.user_id = t.user_id and m.is_active
    join public.employees e on e.id = t.user_id
    left join private.calendar_connections cc on cc.user_id = t.user_id
    where t.org_id = company and t.takes_bookings), '[]'::jsonb);
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_save_offered(requested_card uuid, requested_offered jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
begin
  if jsonb_typeof(requested_offered) is distinct from 'array' or jsonb_array_length(requested_offered) > 6 then
    raise exception 'Offered times must be a short list.' using errcode = '22023';
  end if;
  update public.workflow_cards set
    offered = (
      select coalesce(jsonb_agg(jsonb_build_object(
          'personId', t ->> 'personId', 'person', left(t ->> 'person', 120),
          'startsAt', (t ->> 'startsAt')::timestamptz, 'sentAt', now())), '[]'::jsonb)
      from jsonb_array_elements(requested_offered) t
      where (t ->> 'personId') is not null and (t ->> 'startsAt') is not null),
    updated_at = now()
  where id = requested_card and org_id = company;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
end
$function$;

CREATE OR REPLACE FUNCTION public.workflow_send_text(requested_card uuid, requested_body text, requested_name text DEFAULT NULL::text, requested_address text DEFAULT NULL::text, requested_email text DEFAULT NULL::text, requested_request text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  company uuid := public.booking_staff_org();
  card public.workflow_cards%rowtype;
  sent jsonb;
begin
  select * into card from public.workflow_cards where id = requested_card and org_id = company for update;
  if not found then
    raise exception 'That card is gone.' using errcode = 'P0002';
  end if;
  card := private.workflow_lead(company, card, requested_name, requested_address, requested_email, requested_request, false);
  sent := case when card.lead_id is not null
    then public.agent_send_text(company, card.lead_id, requested_body)
    else public.agent_text_inquiry(company, card.conversation_id, requested_body) end;
  update public.outbound_messages set created_by = auth.uid() where id = (sent ->> 'messageId')::uuid;
  update public.workflow_cards set stage = 'waiting', follow_up_at = private.workflow_follow_up_time(company, suggestion), suggestion = null, suggested_at = null, reason = null, updated_at = now()
  where id = card.id;
  perform private.workflow_log(card.id, company, 'sent', null);
  return jsonb_build_object('cardId', card.id);
end
$function$;

ALTER TABLE "private"."agent_keys" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "private"."agent_keys" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "private"."booking_settings" ALTER COLUMN "buffer_minutes" SET DEFAULT 0;

ALTER TABLE "private"."booking_settings" ALTER COLUMN "travel_minutes" SET DEFAULT 30;

ALTER TABLE "private"."booking_settings" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."calendar_busy" ALTER COLUMN "all_day" SET DEFAULT false;

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "calendar_id" SET DEFAULT 'primary'::text;

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "sync_appointments" SET DEFAULT true;

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "sync_jobs" SET DEFAULT false;

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "status" SET DEFAULT 'connected'::text;

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "connected_at" SET DEFAULT now();

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."calendar_connections" ALTER COLUMN "blocks_everyone" SET DEFAULT false;

ALTER TABLE "private"."calendar_event_links" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."calendar_sync_queue" ALTER COLUMN "queued_at" SET DEFAULT now();

ALTER TABLE "private"."calendar_sync_queue" ALTER COLUMN "attempts" SET DEFAULT 0;

ALTER TABLE "private"."integration_events" ALTER COLUMN "payload" SET DEFAULT '{}'::jsonb;

ALTER TABLE "private"."integration_events" ALTER COLUMN "is_test" SET DEFAULT false;

ALTER TABLE "private"."integration_events" ALTER COLUMN "attempt_count" SET DEFAULT 0;

ALTER TABLE "private"."integration_events" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "private"."integration_events" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."integration_events" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "private"."lead_intake_deliveries" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "private"."lead_intake_deliveries" ALTER COLUMN "payload" SET DEFAULT '{}'::jsonb;

ALTER TABLE "private"."lead_intake_deliveries" ALTER COLUMN "received_at" SET DEFAULT now();

ALTER TABLE "private"."lead_intake_tokens" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "private"."org_messaging" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."org_messaging" ALTER COLUMN "quo_webhook_token" SET DEFAULT encode(gen_random_bytes(18), 'hex'::text);

ALTER TABLE "private"."org_messaging" ALTER COLUMN "quo_synced_conversations" SET DEFAULT 0;

ALTER TABLE "private"."org_stripe" ALTER COLUMN "accept_cards" SET DEFAULT false;

ALTER TABLE "private"."org_stripe" ALTER COLUMN "card_fee_percent" SET DEFAULT 0;

ALTER TABLE "private"."org_stripe" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."photo_annotation_history" ALTER COLUMN "created_at" SET DEFAULT clock_timestamp();

ALTER TABLE "private"."photo_annotation_history" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "private"."stripe_events" ALTER COLUMN "received_at" SET DEFAULT now();

ALTER TABLE "private"."team_availability" ALTER COLUMN "takes_bookings" SET DEFAULT false;

ALTER TABLE "private"."team_availability" ALTER COLUMN "hours" SET DEFAULT '[]'::jsonb;

ALTER TABLE "private"."team_availability" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."travel_times" ALTER COLUMN "fetched_at" SET DEFAULT now();

ALTER TABLE "private"."workflow_settings" ALTER COLUMN "prompt" SET DEFAULT ''::text;

ALTER TABLE "private"."workflow_settings" ALTER COLUMN "skills" SET DEFAULT '[]'::jsonb;

ALTER TABLE "private"."workflow_settings" ALTER COLUMN "appointment_minutes" SET DEFAULT 60;

ALTER TABLE "private"."workflow_settings" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "private"."workflow_settings" ALTER COLUMN "follow_up_max" SET DEFAULT 3;

ALTER TABLE "public"."app_config" ALTER COLUMN "id" SET DEFAULT 'default'::text;

ALTER TABLE "public"."app_config" ALTER COLUMN "maintenance_mode" SET DEFAULT false;

ALTER TABLE "public"."app_config" ALTER COLUMN "settings" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."app_config" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."appointment_requests" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."appointment_requests" ALTER COLUMN "preferred_times" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."appointment_requests" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."appointments" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."appointments" ALTER COLUMN "status" SET DEFAULT 'scheduled'::text;

ALTER TABLE "public"."appointments" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."appointments" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."appointments" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."appointments" ALTER COLUMN "kind" SET DEFAULT 'estimate'::text;

ALTER TABLE "public"."catalog_items" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."catalog_items" ALTER COLUMN "description" SET DEFAULT ''::text;

ALTER TABLE "public"."catalog_items" ALTER COLUMN "unit_price_cents" SET DEFAULT 0;

ALTER TABLE "public"."catalog_items" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."catalog_items" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."change_orders" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."change_orders" ALTER COLUMN "status" SET DEFAULT 'draft'::text;

ALTER TABLE "public"."change_orders" ALTER COLUMN "line_items" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."change_orders" ALTER COLUMN "tax_rate_percent" SET DEFAULT 13;

ALTER TABLE "public"."change_orders" ALTER COLUMN "amount_cents" SET DEFAULT 0;

ALTER TABLE "public"."change_orders" ALTER COLUMN "tax_cents" SET DEFAULT 0;

ALTER TABLE "public"."change_orders" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."change_orders" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."change_orders" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."company_documents" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."company_documents" ALTER COLUMN "byte_size" SET DEFAULT 0;

ALTER TABLE "public"."company_documents" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."contacts" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."contacts" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."contacts" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."contacts" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."conversation_messages" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."conversation_messages" ALTER COLUMN "body" SET DEFAULT ''::text;

ALTER TABLE "public"."conversation_messages" ALTER COLUMN "attachments" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."conversation_messages" ALTER COLUMN "received_at" SET DEFAULT now();

ALTER TABLE "public"."conversation_messages" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."conversations" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."conversations" ALTER COLUMN "is_unread" SET DEFAULT false;

ALTER TABLE "public"."conversations" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."crew_members" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."crews" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."crews" ALTER COLUMN "color" SET DEFAULT 'blue'::text;

ALTER TABLE "public"."crews" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."crews" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."customer_portals" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."customer_portals" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."deal_settings" ALTER COLUMN "drips_paused" SET DEFAULT false;

ALTER TABLE "public"."deal_settings" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."document_assets" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."document_assets" ALTER COLUMN "byte_size" SET DEFAULT 0;

ALTER TABLE "public"."document_assets" ALTER COLUMN "position" SET DEFAULT 0;

ALTER TABLE "public"."document_assets" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."document_assets" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."drip_enrollments" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."drip_enrollments" ALTER COLUMN "entered_at" SET DEFAULT now();

ALTER TABLE "public"."drip_steps" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."drip_steps" ALTER COLUMN "is_enabled" SET DEFAULT true;

ALTER TABLE "public"."drip_steps" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."drip_steps" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."employee_location_points" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."employee_location_points" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."employee_pay_rates" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."employee_pay_rates" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."employee_pay_rates" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."employee_tracking_status" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."employee_tracking_status" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."employee_tracking_status" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."employee_tracking_status" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."employees" ALTER COLUMN "is_active" SET DEFAULT true;

ALTER TABLE "public"."employees" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."employees" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."invoice_payments" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."invoice_payments" ALTER COLUMN "paid_on" SET DEFAULT CURRENT_DATE;

ALTER TABLE "public"."invoice_payments" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."invoice_payments" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."invoice_payments" ALTER COLUMN "source" SET DEFAULT 'manual'::text;

ALTER TABLE "public"."invoice_payments" ALTER COLUMN "fee_cents" SET DEFAULT 0;

ALTER TABLE "public"."invoices" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."invoices" ALTER COLUMN "kind" SET DEFAULT 'standard'::text;

ALTER TABLE "public"."invoices" ALTER COLUMN "status" SET DEFAULT 'draft'::text;

ALTER TABLE "public"."invoices" ALTER COLUMN "line_items" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."invoices" ALTER COLUMN "tax_rate_percent" SET DEFAULT 13;

ALTER TABLE "public"."invoices" ALTER COLUMN "amount_cents" SET DEFAULT 0;

ALTER TABLE "public"."invoices" ALTER COLUMN "tax_cents" SET DEFAULT 0;

ALTER TABLE "public"."invoices" ALTER COLUMN "issued_on" SET DEFAULT CURRENT_DATE;

ALTER TABLE "public"."invoices" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."invoices" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."invoices" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."job_assignments" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."job_assignments" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."job_assignments" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."job_budgets" ALTER COLUMN "version" SET DEFAULT 1;

ALTER TABLE "public"."job_budgets" ALTER COLUMN "labour_allocation_percent" SET DEFAULT 40;

ALTER TABLE "public"."job_budgets" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."job_budgets" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."job_budgets" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."job_budgets" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."job_crews" ALTER COLUMN "assigned_at" SET DEFAULT now();

ALTER TABLE "public"."job_issues" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."job_issues" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."job_issues" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."job_media" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."job_media" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."job_media" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."job_media" ALTER COLUMN "source_provider" SET DEFAULT 'app'::text;

ALTER TABLE "public"."job_media" ALTER COLUMN "source_metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."job_media" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."job_tasks" ALTER COLUMN "sort_order" SET DEFAULT 0;

ALTER TABLE "public"."job_tasks" ALTER COLUMN "versions" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."job_tasks" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."job_tasks" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."job_tasks" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."job_tasks" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."jobs" ALTER COLUMN "contract_amount_cents" SET DEFAULT 0;

ALTER TABLE "public"."jobs" ALTER COLUMN "country" SET DEFAULT 'CA'::text;

ALTER TABLE "public"."jobs" ALTER COLUMN "companycam_project_ids" SET DEFAULT '{}'::text[];

ALTER TABLE "public"."jobs" ALTER COLUMN "is_feed_visible" SET DEFAULT true;

ALTER TABLE "public"."jobs" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."jobs" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."jobs" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."jobs" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."lead_openings" ALTER COLUMN "opened_at" SET DEFAULT now();

ALTER TABLE "public"."leads" ALTER COLUMN "normalized_channel" SET DEFAULT 'unknown'::text;

ALTER TABLE "public"."leads" ALTER COLUMN "is_interior" SET DEFAULT false;

ALTER TABLE "public"."leads" ALTER COLUMN "is_exterior" SET DEFAULT false;

ALTER TABLE "public"."leads" ALTER COLUMN "is_cabinets" SET DEFAULT false;

ALTER TABLE "public"."leads" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."leads" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."leads" ALTER COLUMN "marketing_eligible" SET DEFAULT true;

ALTER TABLE "public"."leads" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."location_alerts" ALTER COLUMN "id" SET DEFAULT extensions.gen_random_uuid();

ALTER TABLE "public"."location_alerts" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."location_alerts" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."location_alerts" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."media_creator_links" ALTER COLUMN "verified_at" SET DEFAULT now();

ALTER TABLE "public"."media_creator_links" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."message_opt_outs" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."message_opt_outs" ALTER COLUMN "category" SET DEFAULT 'all'::text;

ALTER TABLE "public"."notifications" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."notifications" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."org_invitations" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."org_invitations" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."org_invitations" ALTER COLUMN "expires_at" SET DEFAULT (now() + '14 days'::interval);

ALTER TABLE "public"."org_members" ALTER COLUMN "is_active" SET DEFAULT true;

ALTER TABLE "public"."org_members" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."org_members" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."organizations" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."organizations" ALTER COLUMN "timezone" SET DEFAULT 'America/Toronto'::text;

ALTER TABLE "public"."organizations" ALTER COLUMN "status" SET DEFAULT 'active'::text;

ALTER TABLE "public"."organizations" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."organizations" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."organizations" ALTER COLUMN "settings" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "status" SET DEFAULT 'queued'::text;

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "scheduled_for" SET DEFAULT now();

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "attachments" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."outbound_messages" ALTER COLUMN "sent_by_agent" SET DEFAULT false;

ALTER TABLE "public"."pipeline_placements" ALTER COLUMN "moved_at" SET DEFAULT now();

ALTER TABLE "public"."pipeline_placements" ALTER COLUMN "moved_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."pipeline_stages" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."pipeline_stages" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."pipeline_stages" ALTER COLUMN "is_closed" SET DEFAULT false;

ALTER TABLE "public"."pipeline_stages" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."pipeline_stages" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."pipeline_stages" ALTER COLUMN "drips_enabled" SET DEFAULT false;

ALTER TABLE "public"."pipeline_views" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."pipeline_views" ALTER COLUMN "config" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."pipeline_views" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."pipeline_views" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."platform_admins" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."project_document_folders" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."project_document_folders" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."project_document_folders" ALTER COLUMN "updated_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."project_document_folders" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."project_document_folders" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."project_document_templates" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."project_document_templates" ALTER COLUMN "body_html" SET DEFAULT ''::text;

ALTER TABLE "public"."project_document_templates" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."project_document_templates" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."project_document_templates" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."project_documents" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."project_documents" ALTER COLUMN "kind" SET DEFAULT 'file'::text;

ALTER TABLE "public"."project_documents" ALTER COLUMN "byte_size" SET DEFAULT 0;

ALTER TABLE "public"."project_documents" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."project_documents" ALTER COLUMN "updated_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."project_documents" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."project_documents" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."project_label_links" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."project_labels" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."project_labels" ALTER COLUMN "color" SET DEFAULT '#f9dd50'::text;

ALTER TABLE "public"."project_labels" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."project_labels" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."project_notes" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."project_notes" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."project_notes" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."project_notes" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."project_workspace" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."project_workspace" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "org_id" SET DEFAULT private.home_org_id();

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "line_items" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "tax_rate_percent" SET DEFAULT 13;

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."proposal_templates" ALTER COLUMN "packages" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."push_tokens" ALTER COLUMN "is_active" SET DEFAULT true;

ALTER TABLE "public"."push_tokens" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."push_tokens" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."quotes" ALTER COLUMN "amount_cents" SET DEFAULT 0;

ALTER TABLE "public"."quotes" ALTER COLUMN "tax_cents" SET DEFAULT 0;

ALTER TABLE "public"."quotes" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."quotes" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."quotes" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."quotes" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."quotes" ALTER COLUMN "line_items" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."quotes" ALTER COLUMN "tax_rate_percent" SET DEFAULT 13;

ALTER TABLE "public"."quotes" ALTER COLUMN "include_company_documents" SET DEFAULT true;

ALTER TABLE "public"."quotes" ALTER COLUMN "packages" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."reminder_rules" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."reminder_rules" ALTER COLUMN "offset_minutes" SET DEFAULT 0;

ALTER TABLE "public"."reminder_rules" ALTER COLUMN "is_enabled" SET DEFAULT true;

ALTER TABLE "public"."reminder_rules" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."reminder_rules" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."reminder_rules" ALTER COLUMN "checked_by_default" SET DEFAULT true;

ALTER TABLE "public"."task_templates" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."task_templates" ALTER COLUMN "items" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."task_templates" ALTER COLUMN "created_by" SET DEFAULT auth.uid();

ALTER TABLE "public"."task_templates" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."task_templates" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."time_entries" ALTER COLUMN "segments" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."time_entries" ALTER COLUMN "adjustment_history" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."time_entries" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."time_entries" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."time_entries" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."time_entry_events" ALTER COLUMN "metadata" SET DEFAULT '{}'::jsonb;

ALTER TABLE "public"."time_entry_events" ALTER COLUMN "org_id" SET DEFAULT private.acting_org_id();

ALTER TABLE "public"."workflow_cards" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."workflow_cards" ALTER COLUMN "stage" SET DEFAULT 'new'::text;

ALTER TABLE "public"."workflow_cards" ALTER COLUMN "activity_at" SET DEFAULT now();

ALTER TABLE "public"."workflow_cards" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "public"."workflow_cards" ALTER COLUMN "updated_at" SET DEFAULT now();

ALTER TABLE "public"."workflow_cards" ALTER COLUMN "offered" SET DEFAULT '[]'::jsonb;

ALTER TABLE "public"."workflow_events" ALTER COLUMN "id" SET DEFAULT gen_random_uuid();

ALTER TABLE "public"."workflow_events" ALTER COLUMN "created_at" SET DEFAULT now();

ALTER TABLE "private"."agent_keys" ADD CONSTRAINT "agent_keys_key_hash_key" UNIQUE (key_hash);

ALTER TABLE "private"."agent_keys" ADD CONSTRAINT "agent_keys_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 80);

ALTER TABLE "private"."agent_keys" ADD CONSTRAINT "agent_keys_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."booking_settings" ADD CONSTRAINT "booking_settings_buffer_minutes_check" CHECK (buffer_minutes >= 0 AND buffer_minutes <= 120);

ALTER TABLE "private"."booking_settings" ADD CONSTRAINT "booking_settings_pkey" PRIMARY KEY (org_id);

ALTER TABLE "private"."booking_settings" ADD CONSTRAINT "booking_settings_travel_minutes_check" CHECK (travel_minutes >= 0 AND travel_minutes <= 180);

ALTER TABLE "private"."calendar_connections" ADD CONSTRAINT "calendar_connections_pkey" PRIMARY KEY (user_id);

ALTER TABLE "private"."calendar_connections" ADD CONSTRAINT "calendar_connections_status_check" CHECK (status = ANY (ARRAY['connected'::text, 'error'::text, 'disconnecting'::text]));

ALTER TABLE "private"."calendar_event_links" ADD CONSTRAINT "calendar_event_links_pkey" PRIMARY KEY (user_id, source_kind, source_id);

ALTER TABLE "private"."calendar_event_links" ADD CONSTRAINT "calendar_event_links_source_kind_check" CHECK (source_kind = ANY (ARRAY['appointment'::text, 'job'::text]));

ALTER TABLE "private"."calendar_sync_queue" ADD CONSTRAINT "calendar_sync_queue_pkey" PRIMARY KEY (user_id, source_kind, source_id);

ALTER TABLE "private"."calendar_sync_queue" ADD CONSTRAINT "calendar_sync_queue_source_kind_check" CHECK (source_kind = ANY (ARRAY['appointment'::text, 'job'::text]));

ALTER TABLE "private"."integration_events" ADD CONSTRAINT "integration_events_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."integration_events" ADD CONSTRAINT "integration_events_provider_event_key_key" UNIQUE (provider, event_key);

ALTER TABLE "private"."lead_intake_deliveries" ADD CONSTRAINT "lead_intake_deliveries_pkey" PRIMARY KEY (id);

ALTER TABLE "private"."lead_intake_deliveries" ADD CONSTRAINT "lead_intake_deliveries_source_check" CHECK (source = ANY (ARRAY['zapier'::text, 'facebook'::text, 'google'::text]));

ALTER TABLE "private"."lead_intake_deliveries" ADD CONSTRAINT "lead_intake_deliveries_status_check" CHECK (status = ANY (ARRAY['created'::text, 'duplicate'::text, 'test'::text, 'rejected'::text]));

ALTER TABLE "private"."lead_intake_tokens" ADD CONSTRAINT "lead_intake_tokens_pkey" PRIMARY KEY (org_id);

ALTER TABLE "private"."lead_intake_tokens" ADD CONSTRAINT "lead_intake_tokens_token_key" UNIQUE (token);

ALTER TABLE "private"."org_messaging" ADD CONSTRAINT "org_messaging_pkey" PRIMARY KEY (org_id);

ALTER TABLE "private"."org_messaging" ADD CONSTRAINT "org_messaging_quo_from_number_check" CHECK (quo_from_number ~ '^\+[1-9][0-9]{7,14}$'::text);

ALTER TABLE "private"."org_messaging" ADD CONSTRAINT "org_messaging_quo_sync_status_check" CHECK (quo_sync_status = ANY (ARRAY['running'::text, 'done'::text, 'failed'::text]));

ALTER TABLE "private"."org_messaging" ADD CONSTRAINT "org_messaging_reply_to_email_check" CHECK (reply_to_email ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'::text);

ALTER TABLE "private"."org_stripe" ADD CONSTRAINT "org_stripe_card_fee_percent_check" CHECK (card_fee_percent >= 0::numeric AND card_fee_percent <= 10::numeric);

ALTER TABLE "private"."org_stripe" ADD CONSTRAINT "org_stripe_check" CHECK (NOT accept_cards OR secret_key IS NOT NULL AND webhook_secret IS NOT NULL);

ALTER TABLE "private"."org_stripe" ADD CONSTRAINT "org_stripe_pkey" PRIMARY KEY (org_id);

ALTER TABLE "private"."org_stripe" ADD CONSTRAINT "org_stripe_secret_key_check" CHECK (secret_key ~ '^(sk|rk)_(test|live)_[A-Za-z0-9]{16,}$'::text);

ALTER TABLE "private"."org_stripe" ADD CONSTRAINT "org_stripe_webhook_secret_check" CHECK (webhook_secret ~ '^whsec_[A-Za-z0-9+/=]{16,}$'::text);

ALTER TABLE "private"."photo_annotation_history" ADD CONSTRAINT "photo_annotation_history_pkey" PRIMARY KEY (media_id, revision);

ALTER TABLE "private"."stripe_events" ADD CONSTRAINT "stripe_events_outcome_check" CHECK (outcome = ANY (ARRAY['pending'::text, 'recorded'::text, 'already_recorded'::text, 'void'::text, 'locked'::text, 'not_found'::text, 'invalid'::text]));

ALTER TABLE "private"."stripe_events" ADD CONSTRAINT "stripe_events_pkey" PRIMARY KEY (event_id);

ALTER TABLE "private"."team_availability" ADD CONSTRAINT "team_availability_max_per_day_check" CHECK (max_per_day >= 1 AND max_per_day <= 20);

ALTER TABLE "private"."team_availability" ADD CONSTRAINT "team_availability_pkey" PRIMARY KEY (org_id, user_id);

ALTER TABLE "private"."travel_times" ADD CONSTRAINT "travel_times_meters_check" CHECK (meters >= 0);

ALTER TABLE "private"."travel_times" ADD CONSTRAINT "travel_times_pkey" PRIMARY KEY (from_key, to_key);

ALTER TABLE "private"."travel_times" ADD CONSTRAINT "travel_times_seconds_check" CHECK (seconds >= 0);

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_appointment_minutes_check" CHECK (appointment_minutes >= 15 AND appointment_minutes <= 480);

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_follow_up_max_check" CHECK (follow_up_max >= 1 AND follow_up_max <= 6);

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_pkey" PRIMARY KEY (org_id);

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_prompt_check" CHECK (char_length(prompt) <= 8000);

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_skills_check" CHECK (jsonb_typeof(skills) = 'array'::text);

ALTER TABLE "public"."app_config" ADD CONSTRAINT "app_config_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."app_config" ADD CONSTRAINT "app_config_schema_version_check" CHECK (schema_version > 0);

ALTER TABLE "public"."appointment_requests" ADD CONSTRAINT "appointment_requests_note_check" CHECK (char_length(note) <= 1000);

ALTER TABLE "public"."appointment_requests" ADD CONSTRAINT "appointment_requests_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_check" CHECK (ends_at > starts_at AND ends_at <= (starts_at + '7 days'::interval));

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_kind_check" CHECK (kind = ANY (ARRAY['estimate'::text, 'walkthrough'::text, 'punch_out'::text, 'quality_control'::text, 'other'::text]));

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_location_check" CHECK (char_length(location) <= 500);

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_notes_check" CHECK (char_length(notes) <= 4000);

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_status_check" CHECK (status = ANY (ARRAY['scheduled'::text, 'completed'::text, 'cancelled'::text]));

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_title_check" CHECK (char_length(btrim(title)) >= 1 AND char_length(btrim(title)) <= 120);

ALTER TABLE "public"."catalog_items" ADD CONSTRAINT "catalog_items_description_check" CHECK (char_length(description) <= 4000);

ALTER TABLE "public"."catalog_items" ADD CONSTRAINT "catalog_items_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 200);

ALTER TABLE "public"."catalog_items" ADD CONSTRAINT "catalog_items_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."catalog_items" ADD CONSTRAINT "catalog_items_unit_price_cents_check" CHECK (abs(unit_price_cents) <= 100000000);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_decline_reason_check" CHECK (char_length(decline_reason) <= 2000);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_intro_check" CHECK (char_length(intro) <= 10000);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_job_id_number_key" UNIQUE (job_id, number);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 120);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_public_token_key" UNIQUE (public_token);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_signed_name_check" CHECK (char_length(signed_name) <= 200);

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_status_check" CHECK (status = ANY (ARRAY['draft'::text, 'sent'::text, 'accepted'::text, 'declined'::text, 'cancelled'::text]));

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_tax_rate_percent_check" CHECK (tax_rate_percent >= 0::numeric AND tax_rate_percent <= 100::numeric);

ALTER TABLE "public"."company_documents" ADD CONSTRAINT "company_documents_byte_size_check" CHECK (byte_size >= 0);

ALTER TABLE "public"."company_documents" ADD CONSTRAINT "company_documents_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 200);

ALTER TABLE "public"."company_documents" ADD CONSTRAINT "company_documents_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."company_documents" ADD CONSTRAINT "company_documents_storage_path_key" UNIQUE (storage_path);

ALTER TABLE "public"."contacts" ADD CONSTRAINT "contacts_dripjobs_contact_id_key" UNIQUE (dripjobs_contact_id);

ALTER TABLE "public"."contacts" ADD CONSTRAINT "contacts_kind_check" CHECK (kind = ANY (ARRAY['customer'::text, 'contractor'::text, 'supplier'::text, 'other'::text]));

ALTER TABLE "public"."contacts" ADD CONSTRAINT "contacts_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."contacts" ADD CONSTRAINT "contacts_preferred_language_check" CHECK (preferred_language = ANY (ARRAY['en'::text, 'fr'::text]));

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_attachments_check" CHECK (jsonb_typeof(attachments) = 'array'::text);

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_body_check" CHECK (char_length(body) <= 20000);

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_channel_check" CHECK (channel = ANY (ARRAY['email'::text, 'sms'::text, 'call'::text]));

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_direction_check" CHECK (direction = ANY (ARRAY['inbound'::text, 'outbound'::text]));

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_subject_check" CHECK (char_length(subject) <= 500);

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_agent_closed_reason_check" CHECK (char_length(agent_closed_reason) <= 500);

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_check" CHECK (contact_id IS NOT NULL OR handle IS NOT NULL);

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_last_message_channel_check" CHECK (last_message_channel = ANY (ARRAY['email'::text, 'sms'::text, 'call'::text]));

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_last_message_direction_check" CHECK (last_message_direction = ANY (ARRAY['inbound'::text, 'outbound'::text]));

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_name_check" CHECK (char_length(name) <= 200);

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."crew_members" ADD CONSTRAINT "crew_members_pkey" PRIMARY KEY (crew_id, employee_id);

ALTER TABLE "public"."crews" ADD CONSTRAINT "crews_color_check" CHECK (color = ANY (ARRAY['blue'::text, 'green'::text, 'orange'::text, 'purple'::text, 'yellow'::text, 'red'::text, 'gray'::text]));

ALTER TABLE "public"."crews" ADD CONSTRAINT "crews_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 60);

ALTER TABLE "public"."crews" ADD CONSTRAINT "crews_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."customer_portals" ADD CONSTRAINT "customer_portals_pkey" PRIMARY KEY (contact_id);

ALTER TABLE "public"."customer_portals" ADD CONSTRAINT "customer_portals_token_key" UNIQUE (token);

ALTER TABLE "public"."deal_settings" ADD CONSTRAINT "deal_settings_pkey" PRIMARY KEY (record_id);

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_byte_size_check" CHECK (byte_size >= 0);

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_document_kind_check" CHECK (document_kind = ANY (ARRAY['proposal'::text, 'change_order'::text, 'invoice'::text]));

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_kind_check" CHECK (kind = ANY (ARRAY['photo'::text, 'file'::text]));

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 200);

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."drip_enrollments" ADD CONSTRAINT "drip_enrollments_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_body_check" CHECK (char_length(btrim(body)) >= 1 AND char_length(btrim(body)) <= 5000);

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_channel_check" CHECK (channel = ANY (ARRAY['email'::text, 'sms'::text]));

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_check" CHECK (channel = 'sms'::text OR NULLIF(btrim(subject), ''::text) IS NOT NULL);

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_delay_minutes_check" CHECK (delay_minutes >= 0 AND delay_minutes <= 525600);

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_subject_check" CHECK (char_length(subject) <= 200);

ALTER TABLE "public"."employee_location_points" ADD CONSTRAINT "employee_location_points_client_event_id_key" UNIQUE (client_event_id);

ALTER TABLE "public"."employee_location_points" ADD CONSTRAINT "employee_location_points_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."employee_pay_rates" ADD CONSTRAINT "employee_pay_rates_employee_id_effective_from_key" UNIQUE (employee_id, effective_from);

ALTER TABLE "public"."employee_pay_rates" ADD CONSTRAINT "employee_pay_rates_hourly_rate_cents_check" CHECK (hourly_rate_cents >= 0);

ALTER TABLE "public"."employee_pay_rates" ADD CONSTRAINT "employee_pay_rates_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."employee_tracking_status" ADD CONSTRAINT "employee_tracking_status_pkey" PRIMARY KEY (employee_id);

ALTER TABLE "public"."employees" ADD CONSTRAINT "employees_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."employees" ADD CONSTRAINT "employees_role_check" CHECK (role = ANY (ARRAY['admin'::text, 'manager'::text, 'painter'::text]));

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_amount_cents_check" CHECK (amount_cents > 0);

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_fee_cents_check" CHECK (fee_cents >= 0);

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_method_check" CHECK (method = ANY (ARRAY['e-transfer'::text, 'cheque'::text, 'cash'::text, 'card'::text, 'other'::text]));

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_note_check" CHECK (char_length(note) <= 2000);

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_reference_check" CHECK (char_length(reference) <= 200);

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_source_check" CHECK (source = ANY (ARRAY['manual'::text, 'stripe'::text]));

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_check" CHECK (due_on IS NULL OR due_on >= issued_on);

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_kind_check" CHECK (kind = ANY (ARRAY['deposit'::text, 'progress'::text, 'final'::text, 'standard'::text]));

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 120);

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_notes_check" CHECK (char_length(notes) <= 10000);

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_org_id_number_key" UNIQUE (org_id, number);

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_public_token_key" UNIQUE (public_token);

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_status_check" CHECK (status = ANY (ARRAY['draft'::text, 'sent'::text, 'void'::text]));

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_tax_rate_percent_check" CHECK (tax_rate_percent >= 0::numeric AND tax_rate_percent <= 100::numeric);

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_job_id_employee_id_key" UNIQUE (job_id, employee_id);

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_status_check" CHECK (status = ANY (ARRAY['active'::text, 'inactive'::text]));

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_job_id_source_version_key" UNIQUE (job_id, source, version);

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_production_month_first_day_check" CHECK (production_month IS NULL OR production_month = date_trunc('month'::text, production_month::timestamp with time zone)::date);

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_status_check" CHECK (status = ANY (ARRAY['draft'::text, 'active'::text, 'closed'::text, 'superseded'::text]));

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_version_check" CHECK (version > 0);

ALTER TABLE "public"."job_crews" ADD CONSTRAINT "job_crews_pkey" PRIMARY KEY (job_id);

ALTER TABLE "public"."job_issues" ADD CONSTRAINT "job_issues_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_byte_size_check" CHECK (byte_size > 0);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_duration_ms_check" CHECK (duration_ms >= 0);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_exactly_one_project_check" CHECK (num_nonnulls(job_id, lead_id) = 1);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_height_check" CHECK (height > 0);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_media_type_check" CHECK (media_type = ANY (ARRAY['image'::text, 'video'::text]));

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_mime_type_check" CHECK (mime_type = ANY (ARRAY['image/jpeg'::text, 'image/png'::text, 'image/webp'::text, 'image/heic'::text, 'image/heif'::text, 'video/mp4'::text, 'video/quicktime'::text]));

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_object_key_key" UNIQUE (object_key);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_object_key_matches_metadata" CHECK (object_key ~ ((((((('^'::text ||
CASE
    WHEN job_id IS NOT NULL THEN 'jobs/'::text || job_id::text
    ELSE 'leads/'::text || lead_id::text
END) || '/'::text) || id::text) || '(~[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})?'::text) || '[.]'::text) ||
CASE mime_type
    WHEN 'image/jpeg'::text THEN 'jpg'::text
    WHEN 'image/png'::text THEN 'png'::text
    WHEN 'image/webp'::text THEN 'webp'::text
    WHEN 'image/heic'::text THEN 'heic'::text
    WHEN 'image/heif'::text THEN 'heif'::text
    WHEN 'video/mp4'::text THEN 'mp4'::text
    WHEN 'video/quicktime'::text THEN 'mov'::text
    ELSE NULL::text
END) || '$'::text));

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_original_filename_check" CHECK (char_length(original_filename) <= 120);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_source_attribution_check" CHECK (source_provider = 'app'::text AND uploaded_by IS NOT NULL AND source_id IS NULL AND source_project_id IS NULL OR source_provider = 'companycam'::text AND uploaded_by IS NULL AND source_id IS NOT NULL AND source_project_id IS NOT NULL);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_source_id_length_check" CHECK (source_id IS NULL OR char_length(source_id) <= 120);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_source_metadata_object_check" CHECK (jsonb_typeof(source_metadata) = 'object'::text);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_source_project_id_length_check" CHECK (source_project_id IS NULL OR char_length(source_project_id) <= 120);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_source_provider_check" CHECK (source_provider = ANY (ARRAY['app'::text, 'companycam'::text]));

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_width_check" CHECK (width > 0);

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_job_id_source_kind_source_item_id_key" UNIQUE (job_id, source_kind, source_item_id);

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_status_check" CHECK (status = ANY (ARRAY['pending'::text, 'in_progress'::text, 'completed'::text, 'cancelled'::text]));

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_accepted_quote_id_key" UNIQUE (accepted_quote_id);

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_production_month_first_day_check" CHECK (production_month IS NULL OR production_month = date_trunc('month'::text, production_month::timestamp with time zone)::date);

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_schedule_range_check" CHECK (scheduled_on IS NULL OR scheduled_end_on IS NULL OR scheduled_end_on >= scheduled_on);

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_scheduled_times_check" CHECK ((scheduled_start_time IS NULL) = (scheduled_end_time IS NULL) AND (scheduled_end_time IS NULL OR scheduled_end_time > scheduled_start_time));

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_status_check" CHECK (status = ANY (ARRAY['scheduled'::text, 'active'::text, 'completed'::text, 'cancelled'::text, 'archived'::text]));

ALTER TABLE "public"."lead_openings" ADD CONSTRAINT "lead_openings_pkey" PRIMARY KEY (lead_id);

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_agent_handoff_reason_check" CHECK (char_length(agent_handoff_reason) <= 500);

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_dripjobs_deal_id_key" UNIQUE (dripjobs_deal_id);

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_marketing_exclusion_reason_check" CHECK (marketing_eligible AND marketing_exclusion_reason IS NULL OR NOT marketing_eligible AND (marketing_exclusion_reason = ANY (ARRAY['test'::text, 'vendor_test'::text, 'migration_batch'::text, 'legacy_companycam'::text, 'manual'::text])));

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_status_check" CHECK (status = ANY (ARRAY['new'::text, 'contacted'::text, 'estimate_scheduled'::text, 'estimated'::text, 'proposal_sent'::text, 'won'::text, 'lost'::text, 'cancelled'::text]));

ALTER TABLE "public"."location_alerts" ADD CONSTRAINT "location_alerts_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."media_creator_links" ADD CONSTRAINT "media_creator_links_pkey" PRIMARY KEY (source_provider, creator_id);

ALTER TABLE "public"."message_opt_outs" ADD CONSTRAINT "message_opt_outs_category_check" CHECK (category = ANY (ARRAY['all'::text, 'drips'::text, 'reminders'::text]));

ALTER TABLE "public"."message_opt_outs" ADD CONSTRAINT "message_opt_outs_channel_check" CHECK (channel = ANY (ARRAY['email'::text, 'sms'::text]));

ALTER TABLE "public"."message_opt_outs" ADD CONSTRAINT "message_opt_outs_pkey" PRIMARY KEY (contact_id, channel, category);

ALTER TABLE "public"."notifications" ADD CONSTRAINT "notifications_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_code_hash_key" UNIQUE (code_hash);

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_email_check" CHECK (email IS NULL OR length(email) <= 320);

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_role_check" CHECK (role = ANY (ARRAY['admin'::text, 'manager'::text, 'crew'::text]));

ALTER TABLE "public"."org_members" ADD CONSTRAINT "org_members_pkey" PRIMARY KEY (org_id, user_id);

ALTER TABLE "public"."org_members" ADD CONSTRAINT "org_members_role_check" CHECK (role = ANY (ARRAY['owner'::text, 'admin'::text, 'manager'::text, 'crew'::text]));

ALTER TABLE "public"."organizations" ADD CONSTRAINT "organizations_name_check" CHECK (length(btrim(name)) >= 1 AND length(btrim(name)) <= 120);

ALTER TABLE "public"."organizations" ADD CONSTRAINT "organizations_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."organizations" ADD CONSTRAINT "organizations_slug_check" CHECK (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'::text);

ALTER TABLE "public"."organizations" ADD CONSTRAINT "organizations_slug_key" UNIQUE (slug);

ALTER TABLE "public"."organizations" ADD CONSTRAINT "organizations_status_check" CHECK (status = ANY (ARRAY['active'::text, 'suspended'::text]));

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_attachments_check" CHECK (jsonb_typeof(attachments) = 'array'::text);

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_body_check" CHECK (char_length(body) <= 10000);

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_channel_check" CHECK (channel = ANY (ARRAY['email'::text, 'sms'::text]));

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_document_kind_check" CHECK (document_kind = ANY (ARRAY['proposal'::text, 'change_order'::text, 'invoice'::text]));

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_status_check" CHECK (status = ANY (ARRAY['queued'::text, 'sending'::text, 'sent'::text, 'failed'::text, 'skipped'::text, 'cancelled'::text]));

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_subject_check" CHECK (char_length(subject) <= 200);

ALTER TABLE "public"."pipeline_placements" ADD CONSTRAINT "pipeline_placements_pkey" PRIMARY KEY (record_id);

ALTER TABLE "public"."pipeline_stages" ADD CONSTRAINT "pipeline_stages_check" CHECK (pipeline = 'sales'::text AND (record_status = ANY (ARRAY['new'::text, 'contacted'::text, 'estimate_scheduled'::text, 'estimated'::text, 'proposal_sent'::text, 'lost'::text])) OR pipeline = 'jobs'::text AND (record_status = ANY (ARRAY['scheduled'::text, 'active'::text, 'completed'::text])));

ALTER TABLE "public"."pipeline_stages" ADD CONSTRAINT "pipeline_stages_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 60);

ALTER TABLE "public"."pipeline_stages" ADD CONSTRAINT "pipeline_stages_org_id_pipeline_name_key" UNIQUE (org_id, pipeline, name);

ALTER TABLE "public"."pipeline_stages" ADD CONSTRAINT "pipeline_stages_pipeline_check" CHECK (pipeline = ANY (ARRAY['sales'::text, 'jobs'::text]));

ALTER TABLE "public"."pipeline_stages" ADD CONSTRAINT "pipeline_stages_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."pipeline_views" ADD CONSTRAINT "pipeline_views_config_check" CHECK (jsonb_typeof(config) = 'object'::text AND pg_column_size(config) <= 8192);

ALTER TABLE "public"."pipeline_views" ADD CONSTRAINT "pipeline_views_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 60);

ALTER TABLE "public"."pipeline_views" ADD CONSTRAINT "pipeline_views_pipeline_check" CHECK (pipeline = ANY (ARRAY['sales'::text, 'jobs'::text]));

ALTER TABLE "public"."pipeline_views" ADD CONSTRAINT "pipeline_views_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."platform_admins" ADD CONSTRAINT "platform_admins_pkey" PRIMARY KEY (user_id);

ALTER TABLE "public"."project_document_folders" ADD CONSTRAINT "project_document_folders_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 120);

ALTER TABLE "public"."project_document_folders" ADD CONSTRAINT "project_document_folders_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."project_document_templates" ADD CONSTRAINT "project_document_templates_body_html_check" CHECK (char_length(body_html) <= 1000000);

ALTER TABLE "public"."project_document_templates" ADD CONSTRAINT "project_document_templates_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 200);

ALTER TABLE "public"."project_document_templates" ADD CONSTRAINT "project_document_templates_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_document_source_check" CHECK (source_provider IS NULL AND source_id IS NULL OR source_provider = 'companycam'::text AND source_id IS NOT NULL AND char_length(source_id) >= 1 AND char_length(source_id) <= 120);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_body_html_check" CHECK (char_length(body_html) <= 1000000);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_byte_size_check" CHECK (byte_size >= 0);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_check" CHECK (kind = 'file'::text AND storage_path IS NOT NULL AND body_html IS NULL OR kind = 'page'::text AND storage_path IS NULL);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_kind_check" CHECK (kind = ANY (ARRAY['file'::text, 'page'::text]));

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 200);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_storage_path_key" UNIQUE (storage_path);

ALTER TABLE "public"."project_label_links" ADD CONSTRAINT "project_label_links_pkey" PRIMARY KEY (project_id, label_id);

ALTER TABLE "public"."project_labels" ADD CONSTRAINT "project_labels_color_check" CHECK (color ~ '^#[0-9a-fA-F]{6}$'::text);

ALTER TABLE "public"."project_labels" ADD CONSTRAINT "project_labels_name_check" CHECK (length(btrim(name)) >= 1 AND length(btrim(name)) <= 60);

ALTER TABLE "public"."project_labels" ADD CONSTRAINT "project_labels_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."project_notes" ADD CONSTRAINT "project_notes_body_check" CHECK (char_length(btrim(body)) >= 1 AND char_length(btrim(body)) <= 10000);

ALTER TABLE "public"."project_notes" ADD CONSTRAINT "project_notes_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_check" CHECK (((job_id IS NOT NULL)::integer + (lead_id IS NOT NULL)::integer) = 1);

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_check1" CHECK (project_id = COALESCE(job_id, lead_id));

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_check2" CHECK (trashed_at IS NULL OR archived_at IS NOT NULL);

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_job_id_key" UNIQUE (job_id);

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_lead_id_key" UNIQUE (lead_id);

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_name_check" CHECK (length(name) >= 1 AND length(name) <= 200);

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_pkey" PRIMARY KEY (project_id);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_check" CHECK (deposit_percent IS NULL OR deposit_cents IS NULL);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_deposit_cents_check" CHECK (deposit_cents >= 0);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_deposit_percent_check" CHECK (deposit_percent >= 0::numeric AND deposit_percent <= 100::numeric);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_discount_cents_check" CHECK (discount_cents >= 0);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_discount_percent_check" CHECK (discount_percent >= 0::numeric AND discount_percent <= 100::numeric);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_intro_check" CHECK (char_length(intro) <= 10000);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 120);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_one_discount_kind" CHECK (discount_percent IS NULL OR discount_cents IS NULL);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_tax_rate_percent_check" CHECK (tax_rate_percent >= 0::numeric AND tax_rate_percent <= 100::numeric);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_terms_check" CHECK (char_length(terms) <= 20000);

ALTER TABLE "public"."push_tokens" ADD CONSTRAINT "push_tokens_expo_push_token_key" UNIQUE (expo_push_token);

ALTER TABLE "public"."push_tokens" ADD CONSTRAINT "push_tokens_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_decline_reason_check" CHECK (char_length(decline_reason) <= 2000);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_deposit_cents_check" CHECK (deposit_cents >= 0);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_deposit_percent_check" CHECK (deposit_percent >= 0::numeric AND deposit_percent <= 100::numeric);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_discount_cents_check" CHECK (discount_cents >= 0);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_discount_percent_check" CHECK (discount_percent >= 0::numeric AND discount_percent <= 100::numeric);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_dripjobs_proposal_id_key" UNIQUE (dripjobs_proposal_id);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_intro_check" CHECK (char_length(intro) <= 10000);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_one_deposit_kind" CHECK (deposit_percent IS NULL OR deposit_cents IS NULL);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_one_discount_kind" CHECK (discount_percent IS NULL OR discount_cents IS NULL);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_public_token_key" UNIQUE (public_token);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_signed_name_check" CHECK (char_length(signed_name) <= 200);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_status_check" CHECK (status = ANY (ARRAY['draft'::text, 'sent'::text, 'accepted'::text, 'declined'::text, 'expired'::text, 'superseded'::text]));

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_tax_rate_percent_check" CHECK (tax_rate_percent >= 0::numeric AND tax_rate_percent <= 100::numeric);

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_terms_check" CHECK (char_length(terms) <= 20000);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_appointment_kind_check" CHECK (appointment_kind = ANY (ARRAY['estimate'::text, 'walkthrough'::text, 'punch_out'::text, 'quality_control'::text, 'other'::text]));

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_body_check" CHECK (char_length(btrim(body)) >= 1 AND char_length(btrim(body)) <= 5000);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_channel_check" CHECK (channel = ANY (ARRAY['email'::text, 'sms'::text]));

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_check" CHECK (target = 'appointment'::text OR appointment_kind IS NULL);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_check1" CHECK (channel = 'sms'::text OR NULLIF(btrim(subject), ''::text) IS NOT NULL);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_offset_minutes_check" CHECK (offset_minutes >= 0 AND offset_minutes <= 43200);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_subject_check" CHECK (char_length(subject) <= 200);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_target_check" CHECK (target = ANY (ARRAY['appointment'::text, 'job'::text]));

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_trigger_check" CHECK (trigger = ANY (ARRAY['confirmation'::text, 'reminder'::text]));

ALTER TABLE "public"."task_templates" ADD CONSTRAINT "task_templates_items_check" CHECK (jsonb_typeof(items) = 'array'::text AND jsonb_array_length(items) <= 100);

ALTER TABLE "public"."task_templates" ADD CONSTRAINT "task_templates_name_check" CHECK (char_length(btrim(name)) >= 1 AND char_length(btrim(name)) <= 200);

ALTER TABLE "public"."task_templates" ADD CONSTRAINT "task_templates_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_check" CHECK (status = 'active'::text AND ended_at IS NULL OR status <> 'active'::text);

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_client_entry_id_key" UNIQUE (client_entry_id);

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_status_check" CHECK (status = ANY (ARRAY['active'::text, 'completed'::text, 'deleted'::text]));

ALTER TABLE "public"."time_entry_events" ADD CONSTRAINT "time_entry_events_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_check" CHECK (lead_id IS NOT NULL OR conversation_id IS NOT NULL);

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_conversation_id_key" UNIQUE (conversation_id);

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_kind_check" CHECK (kind = ANY (ARRAY['lead'::text, 'missed_call'::text, 'voicemail'::text, 'call'::text, 'text'::text, 'email'::text]));

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_lead_id_key" UNIQUE (lead_id);

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_reason_check" CHECK (char_length(reason) <= 500);

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_stage_check" CHECK (stage = ANY (ARRAY['communication'::text, 'new'::text, 'waiting'::text, 'needs_you'::text, 'booked'::text, 'closed'::text]));

ALTER TABLE "public"."workflow_events" ADD CONSTRAINT "workflow_events_kind_check" CHECK (kind = ANY (ARRAY['suggested'::text, 'needs_you'::text, 'sent'::text, 'booked'::text, 'taken'::text, 'closed'::text, 'reopened'::text, 'follow_up'::text]));

ALTER TABLE "public"."workflow_events" ADD CONSTRAINT "workflow_events_pkey" PRIMARY KEY (id);

ALTER TABLE "public"."workflow_events" ADD CONSTRAINT "workflow_events_summary_check" CHECK (char_length(summary) <= 500);

ALTER TABLE "private"."agent_keys" ADD CONSTRAINT "agent_keys_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "private"."agent_keys" ADD CONSTRAINT "agent_keys_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."booking_settings" ADD CONSTRAINT "booking_settings_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."calendar_busy" ADD CONSTRAINT "calendar_busy_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."calendar_connections" ADD CONSTRAINT "calendar_connections_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."calendar_connections" ADD CONSTRAINT "calendar_connections_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."calendar_event_links" ADD CONSTRAINT "calendar_event_links_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."calendar_sync_queue" ADD CONSTRAINT "calendar_sync_queue_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "private"."integration_events" ADD CONSTRAINT "integration_events_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "private"."lead_intake_deliveries" ADD CONSTRAINT "lead_intake_deliveries_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE SET NULL;

ALTER TABLE "private"."lead_intake_deliveries" ADD CONSTRAINT "lead_intake_deliveries_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."lead_intake_tokens" ADD CONSTRAINT "lead_intake_tokens_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "private"."lead_intake_tokens" ADD CONSTRAINT "lead_intake_tokens_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."org_messaging" ADD CONSTRAINT "org_messaging_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."org_stripe" ADD CONSTRAINT "org_stripe_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."photo_annotation_history" ADD CONSTRAINT "photo_annotation_history_media_id_fkey" FOREIGN KEY (media_id) REFERENCES job_media(id);

ALTER TABLE "private"."photo_annotation_history" ADD CONSTRAINT "photo_annotation_history_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "private"."stripe_events" ADD CONSTRAINT "stripe_events_invoice_id_fkey" FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE SET NULL;

ALTER TABLE "private"."stripe_events" ADD CONSTRAINT "stripe_events_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."team_availability" ADD CONSTRAINT "team_availability_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."team_availability" ADD CONSTRAINT "team_availability_user_id_fkey" FOREIGN KEY (user_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "private"."workflow_settings" ADD CONSTRAINT "workflow_settings_updated_by_fkey" FOREIGN KEY (updated_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."appointment_requests" ADD CONSTRAINT "appointment_requests_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE CASCADE;

ALTER TABLE "public"."appointment_requests" ADD CONSTRAINT "appointment_requests_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_assigned_to_fkey" FOREIGN KEY (assigned_to) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."appointments" ADD CONSTRAINT "appointments_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."catalog_items" ADD CONSTRAINT "catalog_items_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE RESTRICT;

ALTER TABLE "public"."change_orders" ADD CONSTRAINT "change_orders_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."company_documents" ADD CONSTRAINT "company_documents_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."contacts" ADD CONSTRAINT "contacts_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE;

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."conversation_messages" ADD CONSTRAINT "conversation_messages_reply_to_message_fkey" FOREIGN KEY (reply_to_message) REFERENCES outbound_messages(id) ON DELETE SET NULL;

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE CASCADE;

ALTER TABLE "public"."conversations" ADD CONSTRAINT "conversations_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."crew_members" ADD CONSTRAINT "crew_members_crew_id_fkey" FOREIGN KEY (crew_id) REFERENCES crews(id) ON DELETE CASCADE;

ALTER TABLE "public"."crew_members" ADD CONSTRAINT "crew_members_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."crew_members" ADD CONSTRAINT "crew_members_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."crews" ADD CONSTRAINT "crews_lead_employee_id_fkey" FOREIGN KEY (lead_employee_id) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."crews" ADD CONSTRAINT "crews_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."customer_portals" ADD CONSTRAINT "customer_portals_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE CASCADE;

ALTER TABLE "public"."customer_portals" ADD CONSTRAINT "customer_portals_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."customer_portals" ADD CONSTRAINT "customer_portals_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."deal_settings" ADD CONSTRAINT "deal_settings_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."deal_settings" ADD CONSTRAINT "deal_settings_project_manager_id_fkey" FOREIGN KEY (project_manager_id) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."deal_settings" ADD CONSTRAINT "deal_settings_salesperson_id_fkey" FOREIGN KEY (salesperson_id) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."document_assets" ADD CONSTRAINT "document_assets_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."drip_enrollments" ADD CONSTRAINT "drip_enrollments_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."drip_enrollments" ADD CONSTRAINT "drip_enrollments_stage_id_fkey" FOREIGN KEY (stage_id) REFERENCES pipeline_stages(id) ON DELETE CASCADE;

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."drip_steps" ADD CONSTRAINT "drip_steps_stage_id_fkey" FOREIGN KEY (stage_id) REFERENCES pipeline_stages(id) ON DELETE CASCADE;

ALTER TABLE "public"."employee_location_points" ADD CONSTRAINT "employee_location_points_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."employee_location_points" ADD CONSTRAINT "employee_location_points_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE SET NULL;

ALTER TABLE "public"."employee_location_points" ADD CONSTRAINT "employee_location_points_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."employee_location_points" ADD CONSTRAINT "employee_location_points_time_entry_id_fkey" FOREIGN KEY (time_entry_id) REFERENCES time_entries(id) ON DELETE SET NULL;

ALTER TABLE "public"."employee_pay_rates" ADD CONSTRAINT "employee_pay_rates_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."employee_pay_rates" ADD CONSTRAINT "employee_pay_rates_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;

ALTER TABLE "public"."employee_pay_rates" ADD CONSTRAINT "employee_pay_rates_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."employee_tracking_status" ADD CONSTRAINT "employee_tracking_status_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."employee_tracking_status" ADD CONSTRAINT "employee_tracking_status_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE SET NULL;

ALTER TABLE "public"."employee_tracking_status" ADD CONSTRAINT "employee_tracking_status_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."employee_tracking_status" ADD CONSTRAINT "employee_tracking_status_time_entry_id_fkey" FOREIGN KEY (time_entry_id) REFERENCES time_entries(id) ON DELETE SET NULL;

ALTER TABLE "public"."employees" ADD CONSTRAINT "employees_id_fkey" FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_invoice_id_fkey" FOREIGN KEY (invoice_id) REFERENCES invoices(id) ON DELETE CASCADE;

ALTER TABLE "public"."invoice_payments" ADD CONSTRAINT "invoice_payments_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE RESTRICT;

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."invoices" ADD CONSTRAINT "invoices_source_quote_id_fkey" FOREIGN KEY (source_quote_id) REFERENCES quotes(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_assigned_by_fkey" FOREIGN KEY (assigned_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_assignments" ADD CONSTRAINT "job_assignments_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_closed_by_fkey" FOREIGN KEY (closed_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."job_budgets" ADD CONSTRAINT "job_budgets_quote_id_fkey" FOREIGN KEY (quote_id) REFERENCES quotes(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_crews" ADD CONSTRAINT "job_crews_crew_id_fkey" FOREIGN KEY (crew_id) REFERENCES crews(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_crews" ADD CONSTRAINT "job_crews_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_crews" ADD CONSTRAINT "job_crews_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_issues" ADD CONSTRAINT "job_issues_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_issues" ADD CONSTRAINT "job_issues_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_issues" ADD CONSTRAINT "job_issues_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."job_issues" ADD CONSTRAINT "job_issues_task_id_fkey" FOREIGN KEY (task_id) REFERENCES job_tasks(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."job_media" ADD CONSTRAINT "job_media_uploaded_by_fkey" FOREIGN KEY (uploaded_by) REFERENCES auth.users(id);

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_budget_id_fkey" FOREIGN KEY (budget_id) REFERENCES job_budgets(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_completed_by_fkey" FOREIGN KEY (completed_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE CASCADE;

ALTER TABLE "public"."job_tasks" ADD CONSTRAINT "job_tasks_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_accepted_quote_id_fkey" FOREIGN KEY (accepted_quote_id) REFERENCES quotes(id) ON DELETE RESTRICT;

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE RESTRICT;

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE RESTRICT;

ALTER TABLE "public"."jobs" ADD CONSTRAINT "jobs_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."lead_openings" ADD CONSTRAINT "lead_openings_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE CASCADE;

ALTER TABLE "public"."lead_openings" ADD CONSTRAINT "lead_openings_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE RESTRICT;

ALTER TABLE "public"."leads" ADD CONSTRAINT "leads_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."location_alerts" ADD CONSTRAINT "location_alerts_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."location_alerts" ADD CONSTRAINT "location_alerts_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."location_alerts" ADD CONSTRAINT "location_alerts_time_entry_id_fkey" FOREIGN KEY (time_entry_id) REFERENCES time_entries(id) ON DELETE CASCADE;

ALTER TABLE "public"."media_creator_links" ADD CONSTRAINT "media_creator_links_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."media_creator_links" ADD CONSTRAINT "media_creator_links_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."message_opt_outs" ADD CONSTRAINT "message_opt_outs_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE CASCADE;

ALTER TABLE "public"."message_opt_outs" ADD CONSTRAINT "message_opt_outs_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."notifications" ADD CONSTRAINT "notifications_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."notifications" ADD CONSTRAINT "notifications_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_accepted_by_fkey" FOREIGN KEY (accepted_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_invited_by_fkey" FOREIGN KEY (invited_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."org_invitations" ADD CONSTRAINT "org_invitations_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."org_members" ADD CONSTRAINT "org_members_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."org_members" ADD CONSTRAINT "org_members_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."organizations" ADD CONSTRAINT "organizations_created_by_fkey" FOREIGN KEY (created_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_appointment_id_fkey" FOREIGN KEY (appointment_id) REFERENCES appointments(id) ON DELETE CASCADE;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_contact_id_fkey" FOREIGN KEY (contact_id) REFERENCES contacts(id) ON DELETE SET NULL;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE SET NULL;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_drip_step_id_fkey" FOREIGN KEY (drip_step_id) REFERENCES drip_steps(id) ON DELETE SET NULL;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_enrollment_id_fkey" FOREIGN KEY (enrollment_id) REFERENCES drip_enrollments(id) ON DELETE SET NULL;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."outbound_messages" ADD CONSTRAINT "outbound_messages_reminder_rule_id_fkey" FOREIGN KEY (reminder_rule_id) REFERENCES reminder_rules(id) ON DELETE SET NULL;

ALTER TABLE "public"."pipeline_placements" ADD CONSTRAINT "pipeline_placements_moved_by_fkey" FOREIGN KEY (moved_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."pipeline_placements" ADD CONSTRAINT "pipeline_placements_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."pipeline_placements" ADD CONSTRAINT "pipeline_placements_stage_id_fkey" FOREIGN KEY (stage_id) REFERENCES pipeline_stages(id) ON DELETE CASCADE;

ALTER TABLE "public"."pipeline_stages" ADD CONSTRAINT "pipeline_stages_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."pipeline_views" ADD CONSTRAINT "pipeline_views_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."pipeline_views" ADD CONSTRAINT "pipeline_views_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."platform_admins" ADD CONSTRAINT "platform_admins_user_id_fkey" FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;

ALTER TABLE "public"."project_document_folders" ADD CONSTRAINT "project_document_folders_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_document_folders" ADD CONSTRAINT "project_document_folders_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."project_document_folders" ADD CONSTRAINT "project_document_folders_updated_by_fkey" FOREIGN KEY (updated_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_document_templates" ADD CONSTRAINT "project_document_templates_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_document_templates" ADD CONSTRAINT "project_document_templates_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_folder_id_fkey" FOREIGN KEY (folder_id) REFERENCES project_document_folders(id) ON DELETE RESTRICT;

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."project_documents" ADD CONSTRAINT "project_documents_updated_by_fkey" FOREIGN KEY (updated_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_label_links" ADD CONSTRAINT "project_label_links_label_id_fkey" FOREIGN KEY (label_id) REFERENCES project_labels(id) ON DELETE CASCADE;

ALTER TABLE "public"."project_label_links" ADD CONSTRAINT "project_label_links_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."project_label_links" ADD CONSTRAINT "project_label_links_project_id_fkey" FOREIGN KEY (project_id) REFERENCES project_workspace(project_id) ON DELETE CASCADE;

ALTER TABLE "public"."project_labels" ADD CONSTRAINT "project_labels_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."project_notes" ADD CONSTRAINT "project_notes_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_notes" ADD CONSTRAINT "project_notes_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_cover_media_id_fkey" FOREIGN KEY (cover_media_id) REFERENCES job_media(id) ON DELETE SET NULL;

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE RESTRICT;

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE RESTRICT;

ALTER TABLE "public"."project_workspace" ADD CONSTRAINT "project_workspace_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."proposal_templates" ADD CONSTRAINT "proposal_templates_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."push_tokens" ADD CONSTRAINT "push_tokens_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE CASCADE;

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE RESTRICT;

ALTER TABLE "public"."quotes" ADD CONSTRAINT "quotes_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."reminder_rules" ADD CONSTRAINT "reminder_rules_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."task_templates" ADD CONSTRAINT "task_templates_created_by_fkey" FOREIGN KEY (created_by) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."task_templates" ADD CONSTRAINT "task_templates_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_approved_by_fkey" FOREIGN KEY (approved_by) REFERENCES auth.users(id) ON DELETE SET NULL;

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_job_id_fkey" FOREIGN KEY (job_id) REFERENCES jobs(id) ON DELETE RESTRICT;

ALTER TABLE "public"."time_entries" ADD CONSTRAINT "time_entries_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."time_entry_events" ADD CONSTRAINT "time_entry_events_employee_id_fkey" FOREIGN KEY (employee_id) REFERENCES employees(id) ON DELETE RESTRICT;

ALTER TABLE "public"."time_entry_events" ADD CONSTRAINT "time_entry_events_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id);

ALTER TABLE "public"."time_entry_events" ADD CONSTRAINT "time_entry_events_time_entry_id_fkey" FOREIGN KEY (time_entry_id) REFERENCES time_entries(id) ON DELETE CASCADE;

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_conversation_id_fkey" FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE SET NULL;

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_lead_id_fkey" FOREIGN KEY (lead_id) REFERENCES leads(id) ON DELETE CASCADE;

ALTER TABLE "public"."workflow_cards" ADD CONSTRAINT "workflow_cards_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

ALTER TABLE "public"."workflow_events" ADD CONSTRAINT "workflow_events_actor_fkey" FOREIGN KEY (actor) REFERENCES employees(id) ON DELETE SET NULL;

ALTER TABLE "public"."workflow_events" ADD CONSTRAINT "workflow_events_card_id_fkey" FOREIGN KEY (card_id) REFERENCES workflow_cards(id) ON DELETE CASCADE;

ALTER TABLE "public"."workflow_events" ADD CONSTRAINT "workflow_events_org_id_fkey" FOREIGN KEY (org_id) REFERENCES organizations(id) ON DELETE CASCADE;

CREATE INDEX agent_keys_org_idx ON private.agent_keys USING btree (org_id, created_at DESC);

CREATE INDEX calendar_busy_user_idx ON private.calendar_busy USING btree (user_id, starts_at);

CREATE INDEX integration_events_status_idx ON private.integration_events USING btree (processing_status, received_at);

CREATE INDEX private_integration_events_org_id_idx ON private.integration_events USING btree (org_id);

CREATE INDEX lead_intake_deliveries_dedupe_idx ON private.lead_intake_deliveries USING btree (org_id, dedupe_key) WHERE (status = 'created'::text);

CREATE INDEX lead_intake_deliveries_org_idx ON private.lead_intake_deliveries USING btree (org_id, received_at DESC);

CREATE UNIQUE INDEX org_messaging_quo_webhook_token_idx ON private.org_messaging USING btree (quo_webhook_token);

CREATE INDEX private_photo_annotation_history_org_id_idx ON private.photo_annotation_history USING btree (org_id);

CREATE INDEX appointment_requests_contact_idx ON public.appointment_requests USING btree (contact_id, created_at DESC);

CREATE INDEX appointment_requests_org_idx ON public.appointment_requests USING btree (org_id, created_at DESC);

CREATE INDEX appointments_org_time_idx ON public.appointments USING btree (org_id, starts_at);

CREATE INDEX appointments_project_idx ON public.appointments USING btree (project_id, starts_at);

CREATE INDEX catalog_items_org_idx ON public.catalog_items USING btree (org_id, name);

CREATE INDEX change_orders_org_idx ON public.change_orders USING btree (org_id, updated_at DESC);

CREATE INDEX company_documents_org_idx ON public.company_documents USING btree (org_id, name);

CREATE INDEX contacts_normalized_identity_idx ON public.contacts USING btree (normalized_email, normalized_phone) WHERE ((normalized_email IS NOT NULL) AND (normalized_phone IS NOT NULL));

CREATE INDEX contacts_org_id_idx ON public.contacts USING btree (org_id);

CREATE UNIQUE INDEX conversation_messages_provider_idx ON public.conversation_messages USING btree (org_id, channel, provider_message_id) WHERE (provider_message_id IS NOT NULL);

CREATE INDEX conversation_messages_thread_idx ON public.conversation_messages USING btree (conversation_id, received_at DESC);

CREATE UNIQUE INDEX conversations_contact_idx ON public.conversations USING btree (org_id, contact_id) WHERE (contact_id IS NOT NULL);

CREATE UNIQUE INDEX conversations_handle_idx ON public.conversations USING btree (org_id, handle) WHERE (contact_id IS NULL);

CREATE INDEX conversations_inbox_idx ON public.conversations USING btree (org_id, is_unread DESC, last_message_at DESC) WHERE (last_message_at IS NOT NULL);

CREATE INDEX crew_members_employee_idx ON public.crew_members USING btree (employee_id);

CREATE UNIQUE INDEX crews_org_name_idx ON public.crews USING btree (org_id, lower(name));

CREATE INDEX document_assets_document_idx ON public.document_assets USING btree (document_id, "position");

CREATE INDEX document_assets_storage_path_idx ON public.document_assets USING btree (storage_path);

CREATE INDEX drip_enrollments_record_idx ON public.drip_enrollments USING btree (record_id, entered_at DESC);

CREATE INDEX drip_steps_stage_idx ON public.drip_steps USING btree (stage_id, "position");

CREATE INDEX employee_location_points_org_id_idx ON public.employee_location_points USING btree (org_id);

CREATE INDEX location_points_employee_captured_idx ON public.employee_location_points USING btree (employee_id, captured_at DESC);

CREATE INDEX location_points_job_captured_idx ON public.employee_location_points USING btree (job_id, captured_at DESC);

CREATE INDEX employee_pay_rates_org_id_idx ON public.employee_pay_rates USING btree (org_id);

CREATE INDEX employee_tracking_status_org_id_idx ON public.employee_tracking_status USING btree (org_id);

CREATE INDEX invoice_payments_invoice_idx ON public.invoice_payments USING btree (invoice_id);

CREATE UNIQUE INDEX invoice_payments_stripe_reference_idx ON public.invoice_payments USING btree (org_id, reference) WHERE (source = 'stripe'::text);

CREATE INDEX invoices_job_idx ON public.invoices USING btree (job_id);

CREATE INDEX invoices_org_idx ON public.invoices USING btree (org_id, issued_on DESC);

CREATE INDEX job_assignments_employee_idx ON public.job_assignments USING btree (employee_id, status, job_id);

CREATE INDEX job_assignments_org_id_idx ON public.job_assignments USING btree (org_id);

CREATE INDEX job_budgets_job_idx ON public.job_budgets USING btree (job_id, status, version DESC);

CREATE UNIQUE INDEX job_budgets_one_active_operational_idx ON public.job_budgets USING btree (job_id) WHERE ((source = ANY (ARRAY['manual'::text, 'project_budget'::text])) AND (status = 'active'::text));

CREATE INDEX job_budgets_org_id_idx ON public.job_budgets USING btree (org_id);

CREATE INDEX job_budgets_production_month_idx ON public.job_budgets USING btree (production_month);

CREATE INDEX job_crews_crew_idx ON public.job_crews USING btree (crew_id);

CREATE UNIQUE INDEX job_issues_client_id_idx ON public.job_issues USING btree (client_id) WHERE (client_id IS NOT NULL);

CREATE INDEX job_issues_org_id_idx ON public.job_issues USING btree (org_id);

CREATE INDEX job_media_feed_order_idx ON public.job_media USING btree (captured_at DESC NULLS LAST, created_at DESC, id DESC);

CREATE INDEX job_media_gallery_job_order_idx ON public.job_media USING btree (job_id, COALESCE(captured_at, created_at), id);

CREATE INDEX job_media_gallery_lead_order_idx ON public.job_media USING btree (lead_id, COALESCE(captured_at, created_at), id);

CREATE INDEX job_media_job_id_captured_at_idx ON public.job_media USING btree (job_id, captured_at DESC NULLS LAST, created_at DESC);

CREATE INDEX job_media_lead_id_captured_at_idx ON public.job_media USING btree (lead_id, captured_at DESC NULLS LAST, created_at DESC) WHERE (lead_id IS NOT NULL);

CREATE INDEX job_media_org_id_idx ON public.job_media USING btree (org_id);

CREATE UNIQUE INDEX job_media_source_identity_idx ON public.job_media USING btree (source_provider, source_id) WHERE (source_id IS NOT NULL);

CREATE INDEX job_media_uploaded_by_idx ON public.job_media USING btree (uploaded_by);

CREATE INDEX job_tasks_job_idx ON public.job_tasks USING btree (job_id, status, sort_order);

CREATE INDEX job_tasks_org_id_idx ON public.job_tasks USING btree (org_id);

CREATE INDEX jobs_companycam_ids_idx ON public.jobs USING gin (companycam_project_ids);

CREATE INDEX jobs_lead_idx ON public.jobs USING btree (lead_id);

CREATE INDEX jobs_org_id_idx ON public.jobs USING btree (org_id);

CREATE INDEX jobs_production_month_idx ON public.jobs USING btree (production_month);

CREATE INDEX jobs_search_idx ON public.jobs USING gin (to_tsvector('simple'::regconfig, ((((((COALESCE(name, ''::text) || ' '::text) || COALESCE(formatted_address, ''::text)) || ' '::text) || COALESCE(city, ''::text)) || ' '::text) || COALESCE(postal_code, ''::text))));

CREATE INDEX jobs_status_idx ON public.jobs USING btree (status, updated_at DESC);

CREATE INDEX leads_contact_idx ON public.leads USING btree (contact_id);

CREATE UNIQUE INDEX leads_dripjobs_sales_deal_id_uidx ON public.leads USING btree (dripjobs_sales_deal_id) WHERE (dripjobs_sales_deal_id IS NOT NULL);

CREATE INDEX leads_marketing_eligible_created_idx ON public.leads USING btree (created_at DESC) WHERE marketing_eligible;

CREATE INDEX leads_org_id_idx ON public.leads USING btree (org_id);

CREATE INDEX leads_search_idx ON public.leads USING gin (to_tsvector('simple'::regconfig, ((COALESCE(address, ''::text) || ' '::text) || COALESCE(postal_code, ''::text))));

CREATE INDEX leads_stage_idx ON public.leads USING btree (status, captured_at DESC);

CREATE INDEX location_alerts_org_id_idx ON public.location_alerts USING btree (org_id);

CREATE UNIQUE INDEX location_alerts_time_entry_idx ON public.location_alerts USING btree (time_entry_id);

CREATE INDEX media_creator_links_org_id_idx ON public.media_creator_links USING btree (org_id);

CREATE INDEX notifications_unread_idx ON public.notifications USING btree (user_id) WHERE (read_at IS NULL);

CREATE INDEX notifications_user_idx ON public.notifications USING btree (user_id, created_at DESC);

CREATE UNIQUE INDEX org_invitations_open_email_idx ON public.org_invitations USING btree (org_id, email) WHERE ((accepted_at IS NULL) AND (revoked_at IS NULL));

CREATE INDEX org_invitations_org_id_idx ON public.org_invitations USING btree (org_id);

CREATE INDEX org_members_user_id_idx ON public.org_members USING btree (user_id);

CREATE INDEX outbound_messages_appointment_idx ON public.outbound_messages USING btree (appointment_id) WHERE (appointment_id IS NOT NULL);

CREATE INDEX outbound_messages_contact_idx ON public.outbound_messages USING btree (contact_id, scheduled_for DESC) WHERE (contact_id IS NOT NULL);

CREATE INDEX outbound_messages_conversation_idx ON public.outbound_messages USING btree (conversation_id) WHERE (conversation_id IS NOT NULL);

CREATE INDEX outbound_messages_document_idx ON public.outbound_messages USING btree (document_id) WHERE (document_id IS NOT NULL);

CREATE INDEX outbound_messages_due_idx ON public.outbound_messages USING btree (scheduled_for) WHERE (status = ANY (ARRAY['queued'::text, 'sending'::text]));

CREATE INDEX outbound_messages_org_idx ON public.outbound_messages USING btree (org_id, created_at DESC);

CREATE INDEX outbound_messages_provider_idx ON public.outbound_messages USING btree (provider_message_id) WHERE (provider_message_id IS NOT NULL);

CREATE INDEX outbound_messages_record_idx ON public.outbound_messages USING btree (record_id);

CREATE INDEX pipeline_placements_stage_idx ON public.pipeline_placements USING btree (stage_id);

CREATE INDEX pipeline_stages_org_idx ON public.pipeline_stages USING btree (org_id, pipeline, "position");

CREATE UNIQUE INDEX pipeline_views_name_idx ON public.pipeline_views USING btree (user_id, org_id, pipeline, lower(name));

CREATE INDEX project_document_folders_project_idx ON public.project_document_folders USING btree (project_id);

CREATE INDEX project_document_templates_org_idx ON public.project_document_templates USING btree (org_id, created_at);

CREATE INDEX project_documents_project_idx ON public.project_documents USING btree (project_id, folder_id);

CREATE UNIQUE INDEX project_documents_source_identity_idx ON public.project_documents USING btree (org_id, source_provider, source_id) WHERE (source_id IS NOT NULL);

CREATE INDEX project_label_links_org_id_idx ON public.project_label_links USING btree (org_id);

CREATE UNIQUE INDEX project_labels_name ON public.project_labels USING btree (lower(btrim(name)));

CREATE INDEX project_labels_org_id_idx ON public.project_labels USING btree (org_id);

CREATE INDEX project_notes_project_idx ON public.project_notes USING btree (project_id, created_at DESC);

CREATE INDEX project_workspace_org_id_idx ON public.project_workspace USING btree (org_id);

CREATE INDEX proposal_templates_org_idx ON public.proposal_templates USING btree (org_id, name);

CREATE INDEX quotes_lead_idx ON public.quotes USING btree (lead_id, created_at DESC);

CREATE INDEX quotes_org_id_idx ON public.quotes USING btree (org_id);

CREATE INDEX reminder_rules_org_idx ON public.reminder_rules USING btree (org_id, target);

CREATE INDEX task_templates_org_idx ON public.task_templates USING btree (org_id, created_at);

CREATE INDEX time_entries_employee_started_idx ON public.time_entries USING btree (employee_id, started_at DESC);

CREATE INDEX time_entries_job_started_idx ON public.time_entries USING btree (job_id, started_at DESC);

CREATE UNIQUE INDEX time_entries_one_active_per_employee_idx ON public.time_entries USING btree (employee_id) WHERE ((status = 'active'::text) AND (ended_at IS NULL));

CREATE INDEX time_entries_org_id_idx ON public.time_entries USING btree (org_id);

CREATE INDEX time_entry_events_org_id_idx ON public.time_entry_events USING btree (org_id);

CREATE INDEX workflow_cards_board_idx ON public.workflow_cards USING btree (org_id, stage, activity_at DESC);

CREATE INDEX workflow_cards_follow_up_idx ON public.workflow_cards USING btree (follow_up_at) WHERE (stage = 'waiting'::text);

CREATE INDEX workflow_events_card_idx ON public.workflow_events USING btree (card_id, created_at);

CREATE VIEW "public"."admin_photo_feed" WITH (security_invoker=true) AS
 SELECT m.id,
    COALESCE(m.job_id, m.lead_id) AS owner_id,
        CASE
            WHEN m.job_id IS NOT NULL THEN 'job'::text
            ELSE 'lead'::text
        END AS owner_kind,
    COALESCE(w.name,
        CASE
            WHEN m.job_id IS NOT NULL THEN COALESCE(NULLIF(btrim(j.name), ''::text), 'Unnamed job'::text)
            ELSE COALESCE(NULLIF(btrim(c.name), ''::text), 'Unnamed lead'::text)
        END) AS project_name,
        CASE
            WHEN m.job_id IS NOT NULL THEN COALESCE(NULLIF(btrim(j.formatted_address), ''::text), NULLIF(btrim(j.address_line_1), ''::text))
            ELSE COALESCE(
            CASE
                WHEN lower(btrim(l.address)) <> ALL (ARRAY['ca'::text, 'canada'::text]) THEN NULLIF(btrim(l.address), ''::text)
                ELSE NULL::text
            END, NULLIF(concat_ws(', '::text, NULLIF(btrim(l.city), ''::text), NULLIF(btrim(l.province), ''::text), NULLIF(btrim(l.postal_code), ''::text)), ''::text))
        END AS address,
        CASE
            WHEN m.media_type = 'video'::text THEN 'video'::text
            ELSE 'image'::text
        END AS media_type,
    COALESCE(NULLIF(btrim(m.mime_type), ''::text), 'image/jpeg'::text) AS mime_type,
    m.duration_ms,
    COALESCE(m.captured_at, m.created_at) AS display_at,
    m.captured_at,
    m.created_at,
    COALESCE(NULLIF(btrim(m.source_metadata ->> 'creator_name'::text), ''::text), NULLIF(btrim(e.full_name), ''::text), NULLIF(btrim(e.email), ''::text), 'Ottawa Painters'::text) AS creator_name,
    NULLIF(btrim(m.source_metadata ->> 'description'::text), ''::text) AS description
   FROM job_media m
     LEFT JOIN project_workspace w ON w.project_id = COALESCE(m.job_id, m.lead_id)
     LEFT JOIN jobs j ON j.id = m.job_id
     LEFT JOIN leads l ON l.id = m.lead_id
     LEFT JOIN contacts c ON c.id = l.contact_id
     LEFT JOIN employees e ON e.id = m.uploaded_by
  WHERE COALESCE(m.job_id, m.lead_id) IS NOT NULL AND COALESCE(m.captured_at, m.created_at) IS NOT NULL;

CREATE VIEW "public"."job_descriptions" WITH (security_invoker=true) AS
 SELECT job.id AS job_id,
    job.org_id,
        CASE
            WHEN workspace.description IS NOT NULL THEN workspace.description
            ELSE COALESCE(NULLIF(btrim(job.metadata ->> 'project_description'::text), ''::text), NULLIF(btrim(job.metadata ->> 'companycam_description'::text), ''::text), NULLIF(btrim(job.metadata ->> 'description'::text), ''::text), NULLIF(btrim(job.metadata ->> 'scope_description'::text), ''::text), NULLIF(btrim(lead.metadata ->> 'project_description'::text), ''::text), NULLIF(btrim(lead.metadata ->> 'companycam_description'::text), ''::text), NULLIF(btrim(lead.metadata ->> 'description'::text), ''::text))
        END AS body
   FROM jobs job
     LEFT JOIN project_workspace workspace ON workspace.job_id = job.id
     LEFT JOIN leads lead ON lead.id = job.lead_id
UNION ALL
 SELECT lead.id AS job_id,
    lead.org_id,
        CASE
            WHEN workspace.description IS NOT NULL THEN workspace.description
            ELSE COALESCE(NULLIF(btrim(lead.metadata ->> 'project_description'::text), ''::text), NULLIF(btrim(lead.metadata ->> 'companycam_description'::text), ''::text), NULLIF(btrim(lead.metadata ->> 'description'::text), ''::text), NULLIF(btrim(lead.metadata ->> 'scope_description'::text), ''::text))
        END AS body
   FROM leads lead
     LEFT JOIN project_workspace workspace ON workspace.lead_id = lead.id;

CREATE VIEW "public"."project_directory" WITH (security_invoker=true) AS
 WITH projects AS (
         SELECT j.id,
            'job'::text AS kind,
            j.contact_id,
            j.name,
            COALESCE(j.formatted_address, j.address_line_1) AS address,
            j.created_at,
            j.updated_at
           FROM jobs j
          WHERE j.is_feed_visible
        UNION ALL
         SELECT l.id,
            'lead'::text,
            l.contact_id,
            c.name,
            l.address,
            l.created_at,
            l.updated_at
           FROM leads l
             JOIN contacts c ON c.id = l.contact_id
          WHERE NOT (EXISTS ( SELECT 1
                   FROM jobs j
                  WHERE j.lead_id = l.id AND j.is_feed_visible)) AND NOT (EXISTS ( SELECT 1
                   FROM quotes q
                     JOIN jobs j ON j.accepted_quote_id = q.id
                  WHERE q.lead_id = l.id AND j.is_feed_visible))
        )
 SELECT p.id,
    p.kind,
    p.contact_id,
    COALESCE(w.name, p.name) AS name,
    p.address,
    p.created_at,
    p.updated_at,
    w.archived_at,
    w.trashed_at,
    COALESCE(( SELECT jsonb_agg(jsonb_build_object('id', l.id, 'name', l.name, 'color', l.color) ORDER BY l.name) AS jsonb_agg
           FROM project_label_links x
             JOIN project_labels l ON l.id = x.label_id
          WHERE x.project_id = p.id), '[]'::jsonb) AS labels
   FROM projects p
     LEFT JOIN project_workspace w ON w.project_id = p.id;

CREATE VIEW "public"."job_feed" WITH (security_invoker=true) AS
 SELECT job.id,
    job.name,
    job.status,
    job.formatted_address,
    job.address_line_1,
    job.address_line_2,
    job.city,
    job.province,
    job.postal_code,
    job.country,
    job.latitude,
    job.longitude,
    job.companycam_project_ids,
    job.scheduled_on,
    job.started_on,
    job.completed_on,
    job.is_feed_visible,
    job.updated_at,
    budget.budget_minutes,
    usage.used_minutes,
        CASE
            WHEN budget.budget_minutes IS NULL OR budget.budget_minutes = 0 THEN NULL::numeric
            ELSE round(usage.used_minutes::numeric / budget.budget_minutes::numeric * 100::numeric, 2)
        END AS budget_percent_used,
        CASE
            WHEN budget.budget_minutes IS NULL THEN 'not_configured'::text
            WHEN usage.used_minutes > budget.budget_minutes THEN 'over_budget'::text
            WHEN job.status = 'completed'::text THEN 'complete'::text
            ELSE 'active'::text
        END AS budget_status,
    job.lead_id,
    job.org_id,
    rate.budget_hourly_rate_cents,
    ( SELECT NULLIF(description.body, ''::text) AS "nullif"
           FROM job_descriptions description
          WHERE description.job_id = job.id) AS description
   FROM jobs job
     LEFT JOIN LATERAL ( SELECT source.budget_minutes,
            COALESCE(source.hourly_rate_cents, NULLIF(source.metadata ->> 'formula_hourly_rate_cents'::text, ''::text)::integer) AS hourly_rate_cents
           FROM job_budgets source
          WHERE source.job_id = job.id AND (source.status = ANY (ARRAY['active'::text, 'closed'::text]))
          ORDER BY (source.status = 'active'::text) DESC, (source.source = ANY (ARRAY['manual'::text, 'project_budget'::text])) DESC, (source.source = 'manual'::text) DESC, source.version DESC, source.updated_at DESC, source.id
         LIMIT 1) budget ON true
     LEFT JOIN LATERAL ( SELECT
                CASE
                    WHEN budget.budget_minutes > 0 THEN COALESCE(budget.hourly_rate_cents, ( SELECT NULLIF(org.settings #>> '{labour_budget,planning_hourly_rate_cents}'::text[], ''::text)::integer AS "nullif"
                       FROM organizations org
                      WHERE org.id = job.org_id), 3000)
                    ELSE NULL::integer
                END AS budget_hourly_rate_cents) rate ON true
     LEFT JOIN LATERAL ( SELECT private.job_budget_used_minutes(job.id, rate.budget_hourly_rate_cents) AS used_minutes) usage ON true
  WHERE job.is_feed_visible;

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF media_id, org_id ON private.photo_annotation_history FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER calendar_sync AFTER INSERT OR UPDATE ON appointments FOR EACH ROW EXECUTE FUNCTION private.calendar_sync_after_write();

CREATE TRIGGER workflow_appointment_booked AFTER INSERT ON appointments FOR EACH ROW EXECUTE FUNCTION private.workflow_appointment_booked();

CREATE TRIGGER notify_customer_activity AFTER UPDATE OF status ON change_orders FOR EACH ROW WHEN (old.status = 'sent'::text AND (new.status = ANY (ARRAY['accepted'::text, 'declined'::text]))) EXECUTE FUNCTION private.notify_change_order_activity();

CREATE TRIGGER company_document_guard BEFORE INSERT ON company_documents FOR EACH ROW EXECUTE FUNCTION private.company_document_guard();

CREATE TRIGGER broadcast_deletes AFTER DELETE ON contacts REFERENCING OLD TABLE AS old_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes();

CREATE TRIGGER broadcast_inserts AFTER INSERT ON contacts REFERENCING NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes();

CREATE TRIGGER broadcast_updates AFTER UPDATE ON contacts REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes();

CREATE TRIGGER workflow_message_arrived AFTER INSERT OR UPDATE OF call ON conversation_messages FOR EACH ROW EXECUTE FUNCTION private.workflow_message_arrived();

CREATE TRIGGER document_asset_guard BEFORE INSERT ON document_assets FOR EACH ROW EXECUTE FUNCTION private.document_asset_guard();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF time_entry_id, job_id, org_id ON employee_location_points FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF time_entry_id, job_id, org_id ON employee_tracking_status FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER notify_payment_recorded AFTER INSERT ON invoice_payments FOR EACH ROW EXECUTE FUNCTION private.notify_invoice_payment();

CREATE TRIGGER notify_customer_activity AFTER UPDATE OF viewed_at ON invoices FOR EACH ROW WHEN (old.viewed_at IS NULL AND new.viewed_at IS NOT NULL) EXECUTE FUNCTION private.notify_invoice_viewed();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF job_id, org_id ON job_assignments FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER guard_historical_job_budgets BEFORE INSERT OR DELETE OR UPDATE ON job_budgets FOR EACH ROW EXECUTE FUNCTION guard_historical_job_accounting_write();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF job_id, org_id ON job_budgets FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF job_id, org_id ON job_issues FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF job_id, lead_id, org_id ON job_media FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF job_id, org_id ON job_tasks FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER add_document_templates AFTER INSERT ON jobs FOR EACH ROW EXECUTE FUNCTION private.add_job_document_templates();

CREATE TRIGGER calendar_sync AFTER UPDATE OF scheduled_on, scheduled_end_on, scheduled_start_time, scheduled_end_time, name, status, archived_at, formatted_address, is_feed_visible ON jobs FOR EACH ROW EXECUTE FUNCTION private.calendar_sync_after_write();

CREATE TRIGGER guard_historical_job_rows BEFORE INSERT OR DELETE OR UPDATE ON jobs FOR EACH ROW EXECUTE FUNCTION guard_historical_job_row_write();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF lead_id, contact_id, org_id ON jobs FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER sync_drips AFTER INSERT OR UPDATE OF status, scheduled_on, archived_at ON jobs FOR EACH ROW EXECUTE FUNCTION private.sync_drips_after_write();

CREATE TRIGGER broadcast_inserts AFTER INSERT ON lead_openings REFERENCING NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes('leads');

CREATE TRIGGER add_document_templates AFTER INSERT ON leads FOR EACH ROW EXECUTE FUNCTION private.add_lead_document_templates();

CREATE TRIGGER broadcast_deletes AFTER DELETE ON leads REFERENCING OLD TABLE AS old_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes();

CREATE TRIGGER broadcast_inserts AFTER INSERT ON leads REFERENCING NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes();

CREATE TRIGGER broadcast_updates AFTER UPDATE ON leads REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF contact_id, org_id ON leads FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER leads_normalize_channel BEFORE INSERT OR UPDATE OF source, normalized_channel ON leads FOR EACH ROW EXECUTE FUNCTION private.set_lead_channel();

CREATE CONSTRAINT TRIGGER notify_new_lead AFTER INSERT ON leads DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION private.notify_new_lead();

CREATE TRIGGER open_staff_added_leads AFTER INSERT ON leads REFERENCING NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.open_staff_added_leads();

CREATE TRIGGER sync_drips AFTER INSERT OR UPDATE OF status ON leads FOR EACH ROW EXECUTE FUNCTION private.sync_drips_after_write();

CREATE TRIGGER workflow_lead_arrived AFTER INSERT ON leads FOR EACH ROW EXECUTE FUNCTION private.workflow_lead_arrived();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF time_entry_id, org_id ON location_alerts FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER seed_pipelines AFTER INSERT ON organizations FOR EACH ROW EXECUTE FUNCTION private.seed_new_company_pipelines();

CREATE TRIGGER fill_placeholders_on_claim BEFORE UPDATE OF status ON outbound_messages FOR EACH ROW WHEN (old.status = 'queued'::text AND new.status = 'sending'::text) EXECUTE FUNCTION private.fill_message_on_claim();

CREATE TRIGGER outbound_messages_send_now AFTER INSERT ON outbound_messages REFERENCING NEW TABLE AS inserted FOR EACH STATEMENT EXECUTE FUNCTION private.send_messages_now();

CREATE TRIGGER pipeline_placement_guard BEFORE INSERT OR UPDATE ON pipeline_placements FOR EACH ROW EXECUTE FUNCTION private.pipeline_placement_guard();

CREATE TRIGGER sync_drips AFTER INSERT OR UPDATE OF stage_id ON pipeline_placements FOR EACH ROW EXECUTE FUNCTION private.sync_drips_after_write();

CREATE TRIGGER project_document_guard BEFORE INSERT OR UPDATE ON project_document_folders FOR EACH ROW EXECUTE FUNCTION private.project_document_guard();

CREATE TRIGGER project_document_template_guard BEFORE INSERT OR UPDATE ON project_document_templates FOR EACH ROW EXECUTE FUNCTION private.project_document_template_guard();

CREATE TRIGGER project_document_guard BEFORE INSERT OR UPDATE ON project_documents FOR EACH ROW EXECUTE FUNCTION private.project_document_guard();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF project_id, label_id, org_id ON project_label_links FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER project_label_updated BEFORE UPDATE ON project_labels FOR EACH ROW EXECUTE FUNCTION touch_project_label();

CREATE TRIGGER guard_project_workspace BEFORE INSERT OR UPDATE ON project_workspace FOR EACH ROW EXECUTE FUNCTION guard_project_workspace();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF project_id, job_id, lead_id, org_id ON project_workspace FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER validate_project_cover BEFORE INSERT OR UPDATE OF cover_media_id ON project_workspace FOR EACH ROW EXECUTE FUNCTION validate_project_cover();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF lead_id, org_id ON quotes FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER notify_customer_activity AFTER UPDATE OF status, viewed_at ON quotes FOR EACH ROW WHEN (old.status = 'sent'::text AND (new.status = ANY (ARRAY['accepted'::text, 'declined'::text])) OR old.viewed_at IS NULL AND new.viewed_at IS NOT NULL) EXECUTE FUNCTION private.notify_proposal_activity();

CREATE TRIGGER task_template_guard BEFORE INSERT OR UPDATE ON task_templates FOR EACH ROW EXECUTE FUNCTION private.task_template_guard();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF job_id, org_id ON time_entries FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER inherit_org_id BEFORE INSERT OR UPDATE OF time_entry_id, org_id ON time_entry_events FOR EACH ROW EXECUTE FUNCTION private.inherit_org_id();

CREATE TRIGGER broadcast_inserts AFTER INSERT ON workflow_cards REFERENCING NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes('leads');

CREATE TRIGGER broadcast_updates AFTER UPDATE ON workflow_cards REFERENCING OLD TABLE AS old_rows NEW TABLE AS new_rows FOR EACH STATEMENT EXECUTE FUNCTION private.broadcast_record_changes('leads');

CREATE POLICY "app_config_read" ON "public"."app_config" AS PERMISSIVE FOR SELECT TO "anon", "authenticated" USING (true);

CREATE POLICY "org_member_read" ON "public"."appointment_requests" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."appointments" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."catalog_items" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."change_orders" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_delete" ON "public"."company_documents" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."company_documents" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."company_documents" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."contacts" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."conversation_messages" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."conversations" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "member_read" ON "public"."crew_members" AS PERMISSIVE FOR SELECT TO "authenticated" USING (private.is_org_member(org_id));

CREATE POLICY "member_read" ON "public"."crews" AS PERMISSIVE FOR SELECT TO "authenticated" USING (private.is_org_member(org_id));

CREATE POLICY "org_member_read" ON "public"."deal_settings" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_delete" ON "public"."document_assets" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."document_assets" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_update" ON "public"."document_assets" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."document_assets" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."drip_steps" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "own_or_org_manager_read" ON "public"."employee_location_points" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((employee_id = ( SELECT auth.uid() AS uid)) OR (org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "org_manager_write" ON "public"."employee_pay_rates" AS PERMISSIVE FOR ALL TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "own_read" ON "public"."employee_pay_rates" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((employee_id = ( SELECT auth.uid() AS uid)) AND (org_id IN ( SELECT private.my_org_ids() AS my_org_ids))));

CREATE POLICY "own_or_org_manager_read" ON "public"."employee_tracking_status" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((employee_id = ( SELECT auth.uid() AS uid)) OR (org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "self_or_coworker_read" ON "public"."employees" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((id = ( SELECT auth.uid() AS uid)) OR (EXISTS ( SELECT 1
   FROM org_members m
  WHERE ((m.user_id = employees.id) AND (m.org_id IN ( SELECT private.my_org_ids() AS my_org_ids)))))));

CREATE POLICY "org_manager_read" ON "public"."invoice_payments" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."invoices" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."job_assignments" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."job_budgets" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "member_read" ON "public"."job_crews" AS PERMISSIVE FOR SELECT TO "authenticated" USING (private.is_org_member(org_id));

CREATE POLICY "org_member_read" ON "public"."job_issues" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "job_media_hide_trash" ON "public"."job_media" AS RESTRICTIVE FOR SELECT TO "authenticated" USING (((source_metadata ->> 'photo_trashed_at'::text) IS NULL));

CREATE POLICY "org_member_insert" ON "public"."job_media" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((uploaded_by = ( SELECT auth.uid() AS uid)) AND (source_provider = 'app'::text) AND (source_id IS NULL) AND (source_project_id IS NULL) AND (org_id IN ( SELECT private.my_org_ids() AS my_org_ids)) AND (((job_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM jobs j
  WHERE ((j.id = job_media.job_id) AND (j.org_id = job_media.org_id))))) OR ((lead_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM leads l
  WHERE ((l.id = job_media.lead_id) AND (l.org_id = job_media.org_id))))))));

CREATE POLICY "org_member_read" ON "public"."job_media" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)) AND (((job_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM jobs j
  WHERE (j.id = job_media.job_id)))) OR ((lead_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM leads l
  WHERE (l.id = job_media.lead_id)))))));

CREATE POLICY "project_media_hide_project_trash" ON "public"."job_media" AS RESTRICTIVE FOR SELECT TO "authenticated" USING ((NOT (EXISTS ( SELECT 1
   FROM project_workspace w
  WHERE ((w.project_id = COALESCE(job_media.job_id, job_media.lead_id)) AND (w.trashed_at IS NOT NULL))))));

CREATE POLICY "uploader_delete" ON "public"."job_media" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((uploaded_by = ( SELECT auth.uid() AS uid)) AND (org_id IN ( SELECT private.my_org_ids() AS my_org_ids)) AND (((job_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM jobs j
  WHERE (j.id = job_media.job_id)))) OR ((lead_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM leads l
  WHERE (l.id = job_media.lead_id)))))));

CREATE POLICY "org_member_read" ON "public"."job_tasks" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."jobs" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."lead_openings" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."leads" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "own_or_org_manager_read" ON "public"."location_alerts" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((employee_id = ( SELECT auth.uid() AS uid)) OR (org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "org_member_read" ON "public"."media_creator_links" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "own_mark_read" ON "public"."notifications" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((user_id = auth.uid())) WITH CHECK ((user_id = auth.uid()));

CREATE POLICY "own_read" ON "public"."notifications" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((user_id = auth.uid()));

CREATE POLICY "org_manager_read" ON "public"."org_invitations" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_members_same_org_read" ON "public"."org_members" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)) OR ( SELECT private.is_platform_admin() AS is_platform_admin)));

CREATE POLICY "organizations_member_read" ON "public"."organizations" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((id IN ( SELECT private.my_org_ids() AS my_org_ids)) OR ( SELECT private.is_platform_admin() AS is_platform_admin)));

CREATE POLICY "org_manager_read" ON "public"."outbound_messages" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."pipeline_placements" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."pipeline_stages" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "own_read" ON "public"."pipeline_views" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((user_id = ( SELECT auth.uid() AS uid)) AND (org_id = ( SELECT private.home_org_id() AS home_org_id))));

CREATE POLICY "org_manager_delete" ON "public"."project_document_folders" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."project_document_folders" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_update" ON "public"."project_document_folders" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."project_document_folders" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_delete" ON "public"."project_document_templates" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."project_document_templates" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."project_document_templates" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_update" ON "public"."project_document_templates" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_delete" ON "public"."project_documents" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."project_documents" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_update" ON "public"."project_documents" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."project_documents" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_write" ON "public"."project_label_links" AS PERMISSIVE FOR ALL TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."project_label_links" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_write" ON "public"."project_labels" AS PERMISSIVE FOR ALL TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."project_labels" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."project_notes" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."project_workspace" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_update" ON "public"."project_workspace" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."project_workspace" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_delete" ON "public"."proposal_templates" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."proposal_templates" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "own_or_org_manager_read" ON "public"."push_tokens" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((employee_id = ( SELECT auth.uid() AS uid)) OR (EXISTS ( SELECT 1
   FROM org_members m
  WHERE ((m.user_id = push_tokens.employee_id) AND (m.org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)))))));

CREATE POLICY "org_member_read" ON "public"."quotes" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."reminder_rules" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_delete" ON "public"."task_templates" AS PERMISSIVE FOR DELETE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_insert" ON "public"."task_templates" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_read" ON "public"."task_templates" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_manager_update" ON "public"."task_templates" AS PERMISSIVE FOR UPDATE TO "authenticated" USING ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))) WITH CHECK ((org_id IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids)));

CREATE POLICY "org_member_read" ON "public"."time_entries" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "org_member_read" ON "public"."time_entry_events" AS PERMISSIVE FOR SELECT TO "authenticated" USING ((org_id IN ( SELECT private.my_org_ids() AS my_org_ids)));

CREATE POLICY "Company managers delete document assets" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((bucket_id = 'document-assets'::text) AND (private.try_uuid((storage.foldername(name))[1]) IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "Company managers delete project documents" ON "storage"."objects" AS PERMISSIVE FOR DELETE TO "authenticated" USING (((bucket_id = 'project-documents'::text) AND (private.org_of_project(private.try_uuid((storage.foldername(name))[1])) IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "Company managers read document assets" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((bucket_id = 'document-assets'::text) AND (private.try_uuid((storage.foldername(name))[1]) IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "Company managers read message attachments" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((bucket_id = 'message-attachments'::text) AND (private.try_uuid((storage.foldername(name))[1]) IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "Company managers upload document assets" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((bucket_id = 'document-assets'::text) AND (private.try_uuid((storage.foldername(name))[1]) IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "Company managers upload project documents" ON "storage"."objects" AS PERMISSIVE FOR INSERT TO "authenticated" WITH CHECK (((bucket_id = 'project-documents'::text) AND (private.org_of_project(private.try_uuid((storage.foldername(name))[1])) IN ( SELECT private.my_managed_org_ids() AS my_managed_org_ids))));

CREATE POLICY "Company members read project documents" ON "storage"."objects" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((bucket_id = 'project-documents'::text) AND (private.org_of_project(private.try_uuid((storage.foldername(name))[1])) IN ( SELECT private.my_org_ids() AS my_org_ids))));

CREATE POLICY "company members hear lead and contact changes" ON "realtime"."messages" AS PERMISSIVE FOR SELECT TO "authenticated" USING (((extension = 'broadcast'::text) AND (split_part(( SELECT realtime.topic() AS topic), ':'::text, 1) = 'org'::text) AND (split_part(( SELECT realtime.topic() AS topic), ':'::text, 3) = ANY (ARRAY['leads'::text, 'contacts'::text])) AND (split_part(( SELECT realtime.topic() AS topic), ':'::text, 2) IN ( SELECT (org_id.org_id)::text AS org_id
   FROM private.my_org_ids() org_id(org_id)))));

REVOKE ALL ON ALL TABLES IN SCHEMA public, private FROM PUBLIC, anon, authenticated, service_role;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA public, private FROM PUBLIC, anon, authenticated, service_role;

GRANT EXECUTE ON FUNCTION delete_catalog_item(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_catalog_item(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION private.is_manager() TO "authenticated";

GRANT EXECUTE ON FUNCTION private.is_manager() TO "service_role";

GRANT EXECUTE ON FUNCTION accept_my_invitations() TO "authenticated";

GRANT EXECUTE ON FUNCTION accept_my_invitations() TO "service_role";

GRANT EXECUTE ON FUNCTION project_gallery_filtered_page(uuid,text,text,text[],text[],date,date,timestamp with time zone,uuid,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION project_gallery_filtered_page(uuid,text,text,text[],text[],date,date,timestamp with time zone,uuid,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION mark_lead_opened(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION mark_lead_opened(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION set_proposal_company_documents(uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_proposal_company_documents(uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_new_lead_ids() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_new_lead_ids() TO "service_role";

GRANT EXECUTE ON FUNCTION delete_proposal(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_proposal(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION send_proposal(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION send_proposal(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION register_push_token(jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION register_push_token(jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_conversation(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_conversation(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_contact_thread(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_contact_thread(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION set_conversation_read(uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_conversation_read(uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_unread_conversation_count() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_unread_conversation_count() TO "service_role";

GRANT EXECUTE ON FUNCTION purge_expired_employee_location_points(integer) TO "service_role";

GRANT EXECUTE ON FUNCTION purge_expired_employee_location_points(integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_drip_settings(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_drip_settings(text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_outbound_activity(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_outbound_activity(text) TO "service_role";

GRANT EXECUTE ON FUNCTION resolve_reply_token(text) TO "service_role";

GRANT EXECUTE ON FUNCTION receive_inbound_message(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION get_my_unread_notification_count() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_my_unread_notification_count() TO "service_role";

GRANT EXECUTE ON FUNCTION get_quo_webhook(text) TO "service_role";

GRANT EXECUTE ON FUNCTION record_message_delivery(text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION private.my_org_ids() TO "authenticated";

GRANT EXECUTE ON FUNCTION private.is_platform_admin() TO "authenticated";

GRANT EXECUTE ON FUNCTION validate_project_cover() TO PUBLIC;

GRANT EXECUTE ON FUNCTION validate_project_cover() TO "anon";

GRANT EXECUTE ON FUNCTION validate_project_cover() TO "authenticated";

GRANT EXECUTE ON FUNCTION validate_project_cover() TO "service_role";

GRANT EXECUTE ON FUNCTION get_message_preferences(uuid) TO "anon";

GRANT EXECUTE ON FUNCTION get_message_preferences(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_message_preferences(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION private.org_role(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.is_org_member(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.is_org_manager(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_message_preferences(uuid,jsonb) TO "anon";

GRANT EXECUTE ON FUNCTION save_message_preferences(uuid,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_message_preferences(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION set_project_cover(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_project_cover(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION decline_public_proposal(text,text) TO "anon";

GRANT EXECUTE ON FUNCTION decline_public_proposal(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION decline_public_proposal(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION private.my_managed_org_ids() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_timesheet_options() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_timesheet_options() TO "service_role";

GRANT EXECUTE ON FUNCTION save_proposal_page(jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_proposal_page(jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION save_proposal(uuid,uuid,text,jsonb,numeric,numeric,bigint,text,text,uuid,jsonb,text,numeric,bigint,date) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_proposal(uuid,uuid,text,jsonb,numeric,numeric,bigint,text,text,uuid,jsonb,text,numeric,bigint,date) TO "service_role";

GRANT EXECUTE ON FUNCTION save_proposal_template(uuid,text,jsonb,numeric,numeric,bigint,text,text,jsonb,text,numeric,bigint) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_proposal_template(uuid,text,jsonb,numeric,numeric,bigint,text,text,jsonb,text,numeric,bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION duplicate_proposal(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION duplicate_proposal(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_workspace_photo_tags() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_workspace_photo_tags() TO "service_role";

GRANT EXECUTE ON FUNCTION accept_public_proposal(text,text,text[],text,text) TO "anon";

GRANT EXECUTE ON FUNCTION accept_public_proposal(text,text,text[],text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION accept_public_proposal(text,text,text[],text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION view_public_document_language(text,text) TO "anon";

GRANT EXECUTE ON FUNCTION view_public_document_language(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION view_public_document_language(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION set_deal_customer_language(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_deal_customer_language(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_customer_portal_token(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_customer_portal_token(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_payment_settings(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_payment_settings(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_payment_settings(text,text,boolean,numeric) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_payment_settings(text,text,boolean,numeric) TO "service_role";

GRANT EXECUTE ON FUNCTION get_public_payment_options(text) TO "anon";

GRANT EXECUTE ON FUNCTION get_public_payment_options(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_public_payment_options(text) TO "service_role";

GRANT EXECUTE ON FUNCTION stripe_webhook_secret(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION record_stripe_payment(uuid,text,uuid,bigint,bigint,text,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION save_team_availability(uuid,boolean,jsonb,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_team_availability(uuid,boolean,jsonb,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION stripe_checkout_context(text) TO "service_role";

GRANT EXECUTE ON FUNCTION view_public_proposal(text) TO "anon";

GRANT EXECUTE ON FUNCTION view_public_proposal(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION view_public_proposal(text) TO "service_role";

GRANT EXECUTE ON FUNCTION booking_staff_org() TO "authenticated";

GRANT EXECUTE ON FUNCTION booking_staff_org() TO "service_role";

GRANT EXECUTE ON FUNCTION set_change_order_closed(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_change_order_closed(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION private.try_uuid(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.try_uuid(text) TO "service_role";

GRANT EXECUTE ON FUNCTION private.org_of_project(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.org_of_project(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION private.acting_org_id() TO "authenticated";

GRANT EXECUTE ON FUNCTION private.acting_org_id() TO "service_role";

GRANT EXECUTE ON FUNCTION private.set_acting_org(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.set_acting_org(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION private.inherit_org_id() TO PUBLIC;

GRANT EXECUTE ON FUNCTION is_historical_job_accounting_locked(uuid) TO PUBLIC;

GRANT EXECUTE ON FUNCTION is_historical_job_accounting_locked(uuid) TO "anon";

GRANT EXECUTE ON FUNCTION is_historical_job_accounting_locked(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION is_historical_job_accounting_locked(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION guard_historical_job_accounting_write() TO PUBLIC;

GRANT EXECUTE ON FUNCTION guard_historical_job_accounting_write() TO "anon";

GRANT EXECUTE ON FUNCTION guard_historical_job_accounting_write() TO "authenticated";

GRANT EXECUTE ON FUNCTION guard_historical_job_accounting_write() TO "service_role";

GRANT EXECUTE ON FUNCTION guard_historical_job_row_write() TO PUBLIC;

GRANT EXECUTE ON FUNCTION guard_historical_job_row_write() TO "anon";

GRANT EXECUTE ON FUNCTION guard_historical_job_row_write() TO "authenticated";

GRANT EXECUTE ON FUNCTION guard_historical_job_row_write() TO "service_role";

GRANT EXECUTE ON FUNCTION guard_project_workspace() TO PUBLIC;

GRANT EXECUTE ON FUNCTION guard_project_workspace() TO "anon";

GRANT EXECUTE ON FUNCTION guard_project_workspace() TO "authenticated";

GRANT EXECUTE ON FUNCTION guard_project_workspace() TO "service_role";

GRANT EXECUTE ON FUNCTION edit_photo_details(uuid,uuid,text,uuid,text,text[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION edit_photo_details(uuid,uuid,text,uuid,text,text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION private.create_workspace_project(uuid,text,uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.edit_photo_details(uuid,uuid,text,uuid,text,text[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.get_photo_trash(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.move_project_media(uuid,uuid,uuid,text,uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.save_photo_annotations(uuid,uuid,text,uuid,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.set_photo_trash(uuid,uuid,boolean,text,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION convert_lead_to_job(uuid,uuid,text,date) TO "authenticated";

GRANT EXECUTE ON FUNCTION convert_lead_to_job(uuid,uuid,text,date) TO "service_role";

GRANT EXECUTE ON FUNCTION save_pipeline_view(uuid,text,text,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_pipeline_view(uuid,text,text,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION update_customer_contact(uuid,timestamp with time zone,text,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION update_customer_contact(uuid,timestamp with time zone,text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION create_customer_contact(uuid,text,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION create_customer_contact(uuid,text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_pipeline_view(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_pipeline_view(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION publish_quote(uuid,uuid,text,bigint,jsonb,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION publish_quote(uuid,uuid,text,bigint,jsonb,text) TO "service_role";

GRANT EXECUTE ON FUNCTION ensure_lead_clock_in_job(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION ensure_lead_clock_in_job(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_project_profile(uuid,text,text,text,text,text,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_project_profile(uuid,text,text,text,text,text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION duplicate_project_media(uuid,uuid,uuid,text,uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION duplicate_project_media(uuid,uuid,uuid,text,uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_customer_list(text,jsonb,text,boolean,integer,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_customer_list(text,jsonb,text,boolean,integer,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION set_job_status(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_job_status(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_job_budget(uuid,integer,integer,bigint,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_job_budget(uuid,integer,integer,bigint,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_job_task(uuid,uuid,text,text,integer,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_job_task(uuid,uuid,text,text,integer,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION get_booking_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_booking_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION set_job_task_status(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_job_task_status(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION set_job_assignment(uuid,uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_job_assignment(uuid,uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION record_time_entry_command(text,jsonb,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION record_time_entry_command(text,jsonb,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION record_location_update(jsonb,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION record_location_update(jsonb,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION get_customer_list_options() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_customer_list_options() TO "service_role";

GRANT EXECUTE ON FUNCTION edit_team_profile(uuid,text,text,text,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION edit_team_profile(uuid,text,text,text,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION manage_team_account(uuid,uuid,text,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION manage_team_account(uuid,uuid,text,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION save_calculator_rates(jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_calculator_rates(jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION find_customer_matches(text[],text[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION find_customer_matches(text[],text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION import_customers(uuid,jsonb,uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION import_customers(uuid,jsonb,uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION save_booking_settings(integer,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_booking_settings(integer,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION bulk_assign_salesperson(uuid[],uuid[],uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION bulk_assign_salesperson(uuid[],uuid[],uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION bulk_add_label(uuid[],uuid[],uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION bulk_add_label(uuid[],uuid[],uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION cached_travel_times(jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION save_travel_times(jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_save_offered(uuid,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_save_offered(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION private.acting_member() TO "authenticated";

GRANT EXECUTE ON FUNCTION private.acting_member() TO "service_role";

GRANT EXECUTE ON FUNCTION project_gallery_page(uuid,text,text,text,text,date,date,timestamp with time zone,uuid,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION project_gallery_page(uuid,text,text,text,text,date,date,timestamp with time zone,uuid,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION save_photo_annotations(uuid,uuid,text,uuid,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_photo_annotations(uuid,uuid,text,uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION set_photo_trash(uuid,uuid,boolean,text,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_photo_trash(uuid,uuid,boolean,text,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_photo_trash(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_photo_trash(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_photo_annotations(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_photo_annotations(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_send_text(uuid,text,text,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_send_text(uuid,text,text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_change_order(uuid,uuid,text,jsonb,numeric,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_change_order(uuid,uuid,text,jsonb,numeric,text) TO "service_role";

GRANT EXECUTE ON FUNCTION send_change_order(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION send_change_order(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_contacts_page(text,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_contacts_page(text,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION save_invoice(uuid,uuid,text,text,jsonb,numeric,date,date,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_invoice(uuid,uuid,text,text,jsonb,numeric,date,date,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_workflow_area(jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_workflow_area(jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION save_workflow_address_check(uuid,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_workflow_address_check(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION send_invoice(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION send_invoice(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION set_invoice_closed(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_invoice_closed(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_reminder_rule(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_reminder_rule(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_home_company() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_home_company() TO "service_role";

GRANT EXECUTE ON FUNCTION private.web_org_id() TO "authenticated";

GRANT EXECUTE ON FUNCTION save_labour_budget_settings(integer,numeric,numeric) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_labour_budget_settings(integer,numeric,numeric) TO "service_role";

GRANT EXECUTE ON FUNCTION invite_to_company(text,text,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION invite_to_company(text,text,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_labour_budgets_page(text,integer,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_labour_budgets_page(text,integer,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION quo_save_call_notes(uuid,text,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION preview_proposal(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION preview_proposal(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_crew_pay_history(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_crew_pay_history(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_labour_budget_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_labour_budget_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION private.home_org_id() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_company_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_company_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION move_pipeline_card(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION move_pipeline_card(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION create_lead(uuid,uuid,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION create_lead(uuid,uuid,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_invoice_payment(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_invoice_payment(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_company_profile(text,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_company_profile(text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION record_invoice_payment(uuid,bigint,date,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION record_invoice_payment(uuid,bigint,date,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_overview_summary(timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_overview_summary(timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION get_overview_movement(timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_overview_movement(timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION save_drip_step(uuid,uuid,integer,text,text,text,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_drip_step(uuid,uuid,integer,text,text,text,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_drip_step(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_drip_step(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_messaging_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_messaging_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION set_project_lifecycle(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_project_lifecycle(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_contact_project_records(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_contact_project_records(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION set_stage_drips(uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_stage_drips(uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_deals_page(text,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_deals_page(text,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION get_timesheets_page(text,uuid,uuid,text,integer,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_timesheets_page(text,uuid,uuid,text,integer,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION create_workspace_project(uuid,text,uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION create_workspace_project(uuid,text,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_workspace_description(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_workspace_description(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_job_work_summary(timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_job_work_summary(timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION get_photo_feed_page(uuid,text,text,timestamp with time zone,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_photo_feed_page(uuid,text,text,timestamp with time zone,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION touch_project_label() TO PUBLIC;

GRANT EXECUTE ON FUNCTION touch_project_label() TO "anon";

GRANT EXECUTE ON FUNCTION touch_project_label() TO "authenticated";

GRANT EXECUTE ON FUNCTION touch_project_label() TO "service_role";

GRANT EXECUTE ON FUNCTION get_crew_summary(timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_crew_summary(timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION get_photo_feed_summary(uuid,text,text,timestamp with time zone,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_photo_feed_summary(uuid,text,text,timestamp with time zone,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION admin_entry_durations(timestamp with time zone,timestamp with time zone,text,jsonb,boolean,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION admin_entry_durations(timestamp with time zone,timestamp with time zone,text,jsonb,boolean,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION save_workspace_project(uuid,text,text,text,text,text,text,text,uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_workspace_project(uuid,text,text,text,text,text,text,text,uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION project_directory_previews(uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION project_directory_previews(uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION get_workspace_photo_feed_page(uuid,text,text,timestamp with time zone,date,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_workspace_photo_feed_page(uuid,text,text,timestamp with time zone,date,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION set_project_labels(uuid,uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_project_labels(uuid,uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION disconnect_my_calendar() TO "authenticated";

GRANT EXECUTE ON FUNCTION disconnect_my_calendar() TO "service_role";

GRANT EXECUTE ON FUNCTION get_workspace_photo_feed_summary(uuid,text,text,timestamp with time zone,date,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_workspace_photo_feed_summary(uuid,text,text,timestamp with time zone,date,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION move_project_media(uuid,uuid,uuid,text,uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION move_project_media(uuid,uuid,uuid,text,uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION prepare_account_deletion(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION create_company(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION create_company(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION revoke_invitation(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION revoke_invitation(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_invoices(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_invoices(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION decline_public_change_order(text,text) TO "anon";

GRANT EXECUTE ON FUNCTION decline_public_change_order(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION decline_public_change_order(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION private.accept_change_order(text,text,text[]) TO "service_role";

GRANT EXECUTE ON FUNCTION set_job_description(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_job_description(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION list_calendar_events(timestamp with time zone,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION list_calendar_events(timestamp with time zone,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION get_appointments(timestamp with time zone,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_appointments(timestamp with time zone,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION opt_out_of_messages(uuid) TO "anon";

GRANT EXECUTE ON FUNCTION opt_out_of_messages(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION opt_out_of_messages(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION complete_outbound_message(uuid,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION set_deal_settings(uuid,uuid,uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_deal_settings(uuid,uuid,uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION save_project_note(uuid,uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_project_note(uuid,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_project_note(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_project_note(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_calendar_busy(uuid,jsonb,text,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_sales_metrics(date,date) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_sales_metrics(date,date) TO "service_role";

GRANT EXECUTE ON FUNCTION get_deal_overview(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_deal_overview(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_job_schedule(date,date) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_job_schedule(date,date) TO "service_role";

GRANT EXECUTE ON FUNCTION get_report(text,date,date) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_report(text,date,date) TO "service_role";

GRANT EXECUTE ON FUNCTION get_job_costing() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_job_costing() TO "service_role";

GRANT EXECUTE ON FUNCTION save_pipeline_stage(uuid,text,text,text,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_pipeline_stage(uuid,text,text,text,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION move_pipeline_stage(uuid,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION move_pipeline_stage(uuid,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_pipeline_stage(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_pipeline_stage(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_catalog_item(uuid,text,text,bigint) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_catalog_item(uuid,text,text,bigint) TO "service_role";

GRANT EXECUTE ON FUNCTION send_document(text,uuid,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION send_document(text,uuid,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_company_branding(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_company_branding(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_crew_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_crew_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION save_my_calendar_connection(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_my_calendar_connection(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_my_calendar_connection() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_my_calendar_connection() TO "service_role";

GRANT EXECUTE ON FUNCTION save_crew(uuid,text,text,uuid,uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_crew(uuid,text,text,uuid,uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION delete_crew(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION delete_crew(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION complete_calendar_sync(uuid,text,uuid,text,text,text,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION schedule_job(uuid,date,date,boolean,time without time zone,time without time zone,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION schedule_job(uuid,date,date,boolean,time without time zone,time without time zone,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION claim_calendar_sync(integer) TO "service_role";

GRANT EXECUTE ON FUNCTION accept_public_change_order(text,text,text[],text) TO "anon";

GRANT EXECUTE ON FUNCTION accept_public_change_order(text,text,text[],text) TO "authenticated";

GRANT EXECUTE ON FUNCTION accept_public_change_order(text,text,text[],text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_lead_intake_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_lead_intake_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION regenerate_lead_intake_token() TO "authenticated";

GRANT EXECUTE ON FUNCTION regenerate_lead_intake_token() TO "service_role";

GRANT EXECUTE ON FUNCTION receive_lead_intake(text,text,jsonb,jsonb,text,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_drip_preview_records(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_drip_preview_records(text) TO "service_role";

GRANT EXECUTE ON FUNCTION preview_drip_message(text,text,uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION preview_drip_message(text,text,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION send_drip_test(text,text,text,uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION send_drip_test(text,text,text,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_review_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_review_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION save_review_settings(text,integer,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_review_settings(text,integer,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION add_drip_template(uuid,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION add_drip_template(uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_deal_drips(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_deal_drips(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION set_deal_drips_paused(uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_deal_drips_paused(uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION skip_queued_message(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION skip_queued_message(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION private.job_budget_used_minutes(uuid,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION private.job_budget_used_minutes(uuid,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION save_reminder_rule(uuid,text,text,text,integer,text,text,text,boolean,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_reminder_rule(uuid,text,text,text,integer,text,text,text,boolean,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_workspace_media_page(uuid[],text[],text,timestamp with time zone,date,jsonb,boolean,uuid,text[],boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_workspace_media_page(uuid[],text[],text,timestamp with time zone,date,jsonb,boolean,uuid,text[],boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_send_text(uuid,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION claim_calendar_busy(integer) TO "service_role";

GRANT EXECUTE ON FUNCTION set_deal_archived(uuid,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_deal_archived(uuid,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION get_my_notifications(integer,timestamp with time zone,boolean,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_my_notifications(integer,timestamp with time zone,boolean,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION mark_notifications_read(uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION mark_notifications_read(uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION save_reply_to_email(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_reply_to_email(text) TO "service_role";

GRANT EXECUTE ON FUNCTION quo_manager_org() TO "authenticated";

GRANT EXECUTE ON FUNCTION quo_manager_org() TO "service_role";

GRANT EXECUTE ON FUNCTION quo_connection(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION start_quo_sync(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION claim_quo_sync(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_quo_connection(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION clear_quo_connection(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_quo_sync_progress(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION import_quo_conversation(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION save_page_document(uuid,text,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_page_document(uuid,text,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION set_my_calendar_sync(boolean,boolean,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_my_calendar_sync(boolean,boolean,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION apply_task_template(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION apply_task_template(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION claim_outbound_messages(integer) TO "service_role";

GRANT EXECUTE ON FUNCTION list_agent_keys() TO "authenticated";

GRANT EXECUTE ON FUNCTION list_agent_keys() TO "service_role";

GRANT EXECUTE ON FUNCTION create_agent_key(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION create_agent_key(text) TO "service_role";

GRANT EXECUTE ON FUNCTION revoke_agent_key(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION revoke_agent_key(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION reply_to_conversation(uuid,text,text,text,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION reply_to_conversation(uuid,text,text,text,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION queue_customer_message(uuid,text,text,text,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION queue_customer_message(uuid,text,text,text,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION get_earlier_messages(uuid,uuid,timestamp with time zone) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_earlier_messages(uuid,uuid,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION get_inbox(text,text,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_inbox(text,text,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION link_conversation_contact(uuid,uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION link_conversation_contact(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_hand_off(uuid,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION receive_quo_call(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION quo_call(uuid,text,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION booking_context(uuid,timestamp with time zone,timestamp with time zone,uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION save_appointment(uuid,uuid,text,timestamp with time zone,timestamp with time zone,uuid,text,text,text,text,boolean,uuid[]) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_appointment(uuid,uuid,text,timestamp with time zone,timestamp with time zone,uuid,text,text,text,text,boolean,uuid[]) TO "service_role";

GRANT EXECUTE ON FUNCTION request_portal_appointment(text,jsonb,text) TO "anon";

GRANT EXECUTE ON FUNCTION request_portal_appointment(text,jsonb,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION request_portal_appointment(text,jsonb,text) TO "service_role";

GRANT EXECUTE ON FUNCTION view_customer_portal(text) TO "anon";

GRANT EXECUTE ON FUNCTION view_customer_portal(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION view_customer_portal(text) TO "service_role";

GRANT EXECUTE ON FUNCTION get_pipeline_board(text,boolean,boolean) TO "authenticated";

GRANT EXECUTE ON FUNCTION get_pipeline_board(text,boolean,boolean) TO "service_role";

GRANT EXECUTE ON FUNCTION save_portal_preferences(text,text,text) TO "anon";

GRANT EXECUTE ON FUNCTION save_portal_preferences(text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_portal_preferences(text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION set_portal_language(text,text) TO "anon";

GRANT EXECUTE ON FUNCTION set_portal_language(text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION set_portal_language(text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION view_public_invoice(text) TO "anon";

GRANT EXECUTE ON FUNCTION view_public_invoice(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION view_public_invoice(text) TO "service_role";

GRANT EXECUTE ON FUNCTION view_public_change_order(text) TO "anon";

GRANT EXECUTE ON FUNCTION view_public_change_order(text) TO "authenticated";

GRANT EXECUTE ON FUNCTION view_public_change_order(text) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_create_lead(uuid,uuid,text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_new_inquiries(uuid,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_get_inquiry(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_close_inquiry(uuid,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_key_org(text) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_text_inquiry(uuid,uuid,text) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_new_leads(uuid,timestamp with time zone) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_get_lead(uuid,uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION agent_book_estimate(uuid,uuid,uuid,timestamp with time zone,integer) TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_board() TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_board() TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_people() TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_people() TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_card(uuid) TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_card(uuid) TO "service_role";

GRANT EXECUTE ON FUNCTION get_workflow_settings() TO "authenticated";

GRANT EXECUTE ON FUNCTION get_workflow_settings() TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_book(uuid,uuid,timestamp with time zone,text,text,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_book(uuid,uuid,timestamp with time zone,text,text,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_workflow_suggestion(uuid,jsonb) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_workflow_suggestion(uuid,jsonb) TO "service_role";

GRANT EXECUTE ON FUNCTION workflow_move(uuid,text,text) TO "authenticated";

GRANT EXECUTE ON FUNCTION workflow_move(uuid,text,text) TO "service_role";

GRANT EXECUTE ON FUNCTION save_workflow_settings(text,jsonb,integer,integer) TO "authenticated";

GRANT EXECUTE ON FUNCTION save_workflow_settings(text,jsonb,integer,integer) TO "service_role";

GRANT INSERT ON TABLE "public"."conversation_messages" TO "service_role";

GRANT SELECT ON TABLE "public"."conversation_messages" TO "service_role";

GRANT UPDATE ON TABLE "public"."conversation_messages" TO "service_role";

GRANT DELETE ON TABLE "public"."conversation_messages" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."conversation_messages" TO "service_role";

GRANT REFERENCES ON TABLE "public"."conversation_messages" TO "service_role";

GRANT TRIGGER ON TABLE "public"."conversation_messages" TO "service_role";

GRANT SELECT ON TABLE "public"."conversation_messages" TO "authenticated";

GRANT INSERT ON TABLE "public"."crews" TO "service_role";

GRANT SELECT ON TABLE "public"."crews" TO "service_role";

GRANT UPDATE ON TABLE "public"."crews" TO "service_role";

GRANT DELETE ON TABLE "public"."crews" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."crews" TO "service_role";

GRANT REFERENCES ON TABLE "public"."crews" TO "service_role";

GRANT TRIGGER ON TABLE "public"."crews" TO "service_role";

GRANT SELECT ON TABLE "public"."crews" TO "authenticated";

GRANT INSERT ON TABLE "public"."crew_members" TO "service_role";

GRANT SELECT ON TABLE "public"."crew_members" TO "service_role";

GRANT UPDATE ON TABLE "public"."crew_members" TO "service_role";

GRANT DELETE ON TABLE "public"."crew_members" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."crew_members" TO "service_role";

GRANT REFERENCES ON TABLE "public"."crew_members" TO "service_role";

GRANT TRIGGER ON TABLE "public"."crew_members" TO "service_role";

GRANT SELECT ON TABLE "public"."crew_members" TO "authenticated";

GRANT INSERT ON TABLE "public"."job_crews" TO "service_role";

GRANT SELECT ON TABLE "public"."job_crews" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_crews" TO "service_role";

GRANT DELETE ON TABLE "public"."job_crews" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_crews" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_crews" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_crews" TO "service_role";

GRANT SELECT ON TABLE "public"."job_crews" TO "authenticated";

GRANT INSERT ON TABLE "public"."task_templates" TO "service_role";

GRANT SELECT ON TABLE "public"."task_templates" TO "service_role";

GRANT UPDATE ON TABLE "public"."task_templates" TO "service_role";

GRANT DELETE ON TABLE "public"."task_templates" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."task_templates" TO "service_role";

GRANT REFERENCES ON TABLE "public"."task_templates" TO "service_role";

GRANT TRIGGER ON TABLE "public"."task_templates" TO "service_role";

GRANT INSERT ON TABLE "public"."task_templates" TO "authenticated";

GRANT SELECT ON TABLE "public"."task_templates" TO "authenticated";

GRANT UPDATE ON TABLE "public"."task_templates" TO "authenticated";

GRANT DELETE ON TABLE "public"."task_templates" TO "authenticated";

GRANT INSERT ON TABLE "public"."reminder_rules" TO "service_role";

GRANT SELECT ON TABLE "public"."reminder_rules" TO "service_role";

GRANT UPDATE ON TABLE "public"."reminder_rules" TO "service_role";

GRANT DELETE ON TABLE "public"."reminder_rules" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."reminder_rules" TO "service_role";

GRANT REFERENCES ON TABLE "public"."reminder_rules" TO "service_role";

GRANT TRIGGER ON TABLE "public"."reminder_rules" TO "service_role";

GRANT SELECT ON TABLE "public"."reminder_rules" TO "authenticated";

GRANT INSERT ON TABLE "public"."catalog_items" TO "service_role";

GRANT SELECT ON TABLE "public"."catalog_items" TO "service_role";

GRANT UPDATE ON TABLE "public"."catalog_items" TO "service_role";

GRANT DELETE ON TABLE "public"."catalog_items" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."catalog_items" TO "service_role";

GRANT REFERENCES ON TABLE "public"."catalog_items" TO "service_role";

GRANT TRIGGER ON TABLE "public"."catalog_items" TO "service_role";

GRANT SELECT ON TABLE "public"."catalog_items" TO "authenticated";

GRANT INSERT ON TABLE "public"."document_assets" TO "service_role";

GRANT SELECT ON TABLE "public"."document_assets" TO "service_role";

GRANT UPDATE ON TABLE "public"."document_assets" TO "service_role";

GRANT DELETE ON TABLE "public"."document_assets" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."document_assets" TO "service_role";

GRANT REFERENCES ON TABLE "public"."document_assets" TO "service_role";

GRANT TRIGGER ON TABLE "public"."document_assets" TO "service_role";

GRANT INSERT ON TABLE "public"."document_assets" TO "authenticated";

GRANT SELECT ON TABLE "public"."document_assets" TO "authenticated";

GRANT UPDATE ON TABLE "public"."document_assets" TO "authenticated";

GRANT DELETE ON TABLE "public"."document_assets" TO "authenticated";

GRANT INSERT ON TABLE "public"."company_documents" TO "service_role";

GRANT SELECT ON TABLE "public"."company_documents" TO "service_role";

GRANT UPDATE ON TABLE "public"."company_documents" TO "service_role";

GRANT DELETE ON TABLE "public"."company_documents" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."company_documents" TO "service_role";

GRANT REFERENCES ON TABLE "public"."company_documents" TO "service_role";

GRANT TRIGGER ON TABLE "public"."company_documents" TO "service_role";

GRANT INSERT ON TABLE "public"."company_documents" TO "authenticated";

GRANT SELECT ON TABLE "public"."company_documents" TO "authenticated";

GRANT UPDATE ON TABLE "public"."company_documents" TO "authenticated";

GRANT DELETE ON TABLE "public"."company_documents" TO "authenticated";

GRANT INSERT ON TABLE "public"."platform_admins" TO "service_role";

GRANT SELECT ON TABLE "public"."platform_admins" TO "service_role";

GRANT UPDATE ON TABLE "public"."platform_admins" TO "service_role";

GRANT DELETE ON TABLE "public"."platform_admins" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."platform_admins" TO "service_role";

GRANT REFERENCES ON TABLE "public"."platform_admins" TO "service_role";

GRANT TRIGGER ON TABLE "public"."platform_admins" TO "service_role";

GRANT INSERT ON TABLE "public"."organizations" TO "service_role";

GRANT SELECT ON TABLE "public"."organizations" TO "service_role";

GRANT UPDATE ON TABLE "public"."organizations" TO "service_role";

GRANT DELETE ON TABLE "public"."organizations" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."organizations" TO "service_role";

GRANT REFERENCES ON TABLE "public"."organizations" TO "service_role";

GRANT TRIGGER ON TABLE "public"."organizations" TO "service_role";

GRANT SELECT ON TABLE "public"."organizations" TO "authenticated";

GRANT INSERT ON TABLE "public"."org_members" TO "service_role";

GRANT SELECT ON TABLE "public"."org_members" TO "service_role";

GRANT UPDATE ON TABLE "public"."org_members" TO "service_role";

GRANT DELETE ON TABLE "public"."org_members" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."org_members" TO "service_role";

GRANT REFERENCES ON TABLE "public"."org_members" TO "service_role";

GRANT TRIGGER ON TABLE "public"."org_members" TO "service_role";

GRANT SELECT ON TABLE "public"."org_members" TO "authenticated";

GRANT INSERT ON TABLE "public"."notifications" TO "service_role";

GRANT SELECT ON TABLE "public"."notifications" TO "service_role";

GRANT UPDATE ON TABLE "public"."notifications" TO "service_role";

GRANT DELETE ON TABLE "public"."notifications" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."notifications" TO "service_role";

GRANT REFERENCES ON TABLE "public"."notifications" TO "service_role";

GRANT TRIGGER ON TABLE "public"."notifications" TO "service_role";

GRANT SELECT ON TABLE "public"."notifications" TO "authenticated";

GRANT INSERT ON TABLE "public"."workflow_cards" TO "service_role";

GRANT SELECT ON TABLE "public"."workflow_cards" TO "service_role";

GRANT UPDATE ON TABLE "public"."workflow_cards" TO "service_role";

GRANT DELETE ON TABLE "public"."workflow_cards" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."workflow_cards" TO "service_role";

GRANT REFERENCES ON TABLE "public"."workflow_cards" TO "service_role";

GRANT TRIGGER ON TABLE "public"."workflow_cards" TO "service_role";

GRANT INSERT ON TABLE "public"."job_feed" TO "service_role";

GRANT SELECT ON TABLE "public"."job_feed" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_feed" TO "service_role";

GRANT DELETE ON TABLE "public"."job_feed" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_feed" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_feed" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_feed" TO "service_role";

GRANT SELECT ON TABLE "public"."job_feed" TO "authenticated";

GRANT INSERT ON TABLE "public"."workflow_events" TO "service_role";

GRANT SELECT ON TABLE "public"."workflow_events" TO "service_role";

GRANT UPDATE ON TABLE "public"."workflow_events" TO "service_role";

GRANT DELETE ON TABLE "public"."workflow_events" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."workflow_events" TO "service_role";

GRANT REFERENCES ON TABLE "public"."workflow_events" TO "service_role";

GRANT TRIGGER ON TABLE "public"."workflow_events" TO "service_role";

GRANT INSERT ON TABLE "public"."job_descriptions" TO "service_role";

GRANT SELECT ON TABLE "public"."job_descriptions" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_descriptions" TO "service_role";

GRANT DELETE ON TABLE "public"."job_descriptions" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_descriptions" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_descriptions" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_descriptions" TO "service_role";

GRANT SELECT ON TABLE "public"."job_descriptions" TO "authenticated";

GRANT INSERT ON TABLE "public"."org_invitations" TO "service_role";

GRANT SELECT ON TABLE "public"."org_invitations" TO "service_role";

GRANT UPDATE ON TABLE "public"."org_invitations" TO "service_role";

GRANT DELETE ON TABLE "public"."org_invitations" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."org_invitations" TO "service_role";

GRANT REFERENCES ON TABLE "public"."org_invitations" TO "service_role";

GRANT TRIGGER ON TABLE "public"."org_invitations" TO "service_role";

GRANT SELECT ON TABLE "public"."org_invitations" TO "authenticated";

GRANT INSERT ON TABLE "public"."pipeline_views" TO "service_role";

GRANT SELECT ON TABLE "public"."pipeline_views" TO "service_role";

GRANT UPDATE ON TABLE "public"."pipeline_views" TO "service_role";

GRANT DELETE ON TABLE "public"."pipeline_views" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."pipeline_views" TO "service_role";

GRANT REFERENCES ON TABLE "public"."pipeline_views" TO "service_role";

GRANT TRIGGER ON TABLE "public"."pipeline_views" TO "service_role";

GRANT SELECT ON TABLE "public"."pipeline_views" TO "authenticated";

GRANT INSERT ON TABLE "public"."conversations" TO "service_role";

GRANT SELECT ON TABLE "public"."conversations" TO "service_role";

GRANT UPDATE ON TABLE "public"."conversations" TO "service_role";

GRANT DELETE ON TABLE "public"."conversations" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."conversations" TO "service_role";

GRANT REFERENCES ON TABLE "public"."conversations" TO "service_role";

GRANT TRIGGER ON TABLE "public"."conversations" TO "service_role";

GRANT SELECT ON TABLE "public"."conversations" TO "authenticated";

GRANT SELECT ON TABLE "public"."jobs" TO "authenticated";

GRANT INSERT ON TABLE "public"."jobs" TO "service_role";

GRANT SELECT ON TABLE "public"."jobs" TO "service_role";

GRANT UPDATE ON TABLE "public"."jobs" TO "service_role";

GRANT DELETE ON TABLE "public"."jobs" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."jobs" TO "service_role";

GRANT REFERENCES ON TABLE "public"."jobs" TO "service_role";

GRANT TRIGGER ON TABLE "public"."jobs" TO "service_role";

GRANT SELECT ON TABLE "public"."job_budgets" TO "authenticated";

GRANT INSERT ON TABLE "public"."job_budgets" TO "service_role";

GRANT SELECT ON TABLE "public"."job_budgets" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_budgets" TO "service_role";

GRANT DELETE ON TABLE "public"."job_budgets" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_budgets" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_budgets" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_budgets" TO "service_role";

GRANT SELECT ON TABLE "public"."lead_openings" TO "anon";

GRANT REFERENCES ON TABLE "public"."lead_openings" TO "anon";

GRANT TRIGGER ON TABLE "public"."lead_openings" TO "anon";

GRANT SELECT ON TABLE "public"."lead_openings" TO "authenticated";

GRANT REFERENCES ON TABLE "public"."lead_openings" TO "authenticated";

GRANT TRIGGER ON TABLE "public"."lead_openings" TO "authenticated";

GRANT INSERT ON TABLE "public"."lead_openings" TO "service_role";

GRANT SELECT ON TABLE "public"."lead_openings" TO "service_role";

GRANT UPDATE ON TABLE "public"."lead_openings" TO "service_role";

GRANT DELETE ON TABLE "public"."lead_openings" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."lead_openings" TO "service_role";

GRANT REFERENCES ON TABLE "public"."lead_openings" TO "service_role";

GRANT TRIGGER ON TABLE "public"."lead_openings" TO "service_role";

GRANT INSERT ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT SELECT ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT UPDATE ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT DELETE ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT TRUNCATE ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT REFERENCES ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT TRIGGER ON TABLE "public"."admin_photo_feed" TO "authenticated";

GRANT INSERT ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT SELECT ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT UPDATE ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT DELETE ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT REFERENCES ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT TRIGGER ON TABLE "public"."admin_photo_feed" TO "service_role";

GRANT INSERT ON TABLE "public"."customer_portals" TO "service_role";

GRANT SELECT ON TABLE "public"."customer_portals" TO "service_role";

GRANT UPDATE ON TABLE "public"."customer_portals" TO "service_role";

GRANT DELETE ON TABLE "public"."customer_portals" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."customer_portals" TO "service_role";

GRANT REFERENCES ON TABLE "public"."customer_portals" TO "service_role";

GRANT TRIGGER ON TABLE "public"."customer_portals" TO "service_role";

GRANT INSERT ON TABLE "public"."appointment_requests" TO "service_role";

GRANT SELECT ON TABLE "public"."appointment_requests" TO "service_role";

GRANT UPDATE ON TABLE "public"."appointment_requests" TO "service_role";

GRANT DELETE ON TABLE "public"."appointment_requests" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."appointment_requests" TO "service_role";

GRANT REFERENCES ON TABLE "public"."appointment_requests" TO "service_role";

GRANT TRIGGER ON TABLE "public"."appointment_requests" TO "service_role";

GRANT SELECT ON TABLE "public"."appointment_requests" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_workspace" TO "service_role";

GRANT SELECT ON TABLE "public"."project_workspace" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_workspace" TO "service_role";

GRANT DELETE ON TABLE "public"."project_workspace" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_workspace" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_workspace" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_workspace" TO "service_role";

GRANT INSERT ON TABLE "public"."project_workspace" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_workspace" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_workspace" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_labels" TO "service_role";

GRANT SELECT ON TABLE "public"."project_labels" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_labels" TO "service_role";

GRANT DELETE ON TABLE "public"."project_labels" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_labels" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_labels" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_labels" TO "service_role";

GRANT INSERT ON TABLE "public"."project_labels" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_labels" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_labels" TO "authenticated";

GRANT DELETE ON TABLE "public"."project_labels" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_label_links" TO "service_role";

GRANT SELECT ON TABLE "public"."project_label_links" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_label_links" TO "service_role";

GRANT DELETE ON TABLE "public"."project_label_links" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_label_links" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_label_links" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_label_links" TO "service_role";

GRANT INSERT ON TABLE "public"."project_label_links" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_label_links" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_label_links" TO "authenticated";

GRANT DELETE ON TABLE "public"."project_label_links" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_directory" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_directory" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_directory" TO "authenticated";

GRANT DELETE ON TABLE "public"."project_directory" TO "authenticated";

GRANT TRUNCATE ON TABLE "public"."project_directory" TO "authenticated";

GRANT REFERENCES ON TABLE "public"."project_directory" TO "authenticated";

GRANT TRIGGER ON TABLE "public"."project_directory" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_directory" TO "service_role";

GRANT SELECT ON TABLE "public"."project_directory" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_directory" TO "service_role";

GRANT DELETE ON TABLE "public"."project_directory" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_directory" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_directory" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_directory" TO "service_role";

GRANT INSERT ON TABLE "public"."job_media" TO "service_role";

GRANT SELECT ON TABLE "public"."job_media" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_media" TO "service_role";

GRANT DELETE ON TABLE "public"."job_media" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_media" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_media" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_media" TO "service_role";

GRANT INSERT ON TABLE "public"."job_media" TO "authenticated";

GRANT SELECT ON TABLE "public"."job_media" TO "authenticated";

GRANT INSERT ON TABLE "public"."media_creator_links" TO "service_role";

GRANT SELECT ON TABLE "public"."media_creator_links" TO "service_role";

GRANT UPDATE ON TABLE "public"."media_creator_links" TO "service_role";

GRANT DELETE ON TABLE "public"."media_creator_links" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."media_creator_links" TO "service_role";

GRANT REFERENCES ON TABLE "public"."media_creator_links" TO "service_role";

GRANT TRIGGER ON TABLE "public"."media_creator_links" TO "service_role";

GRANT SELECT ON TABLE "public"."media_creator_links" TO "authenticated";

GRANT INSERT ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT SELECT ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT UPDATE ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT DELETE ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT REFERENCES ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT TRIGGER ON TABLE "public"."pipeline_placements" TO "service_role";

GRANT SELECT ON TABLE "public"."pipeline_placements" TO "authenticated";

GRANT INSERT ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT SELECT ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT UPDATE ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT DELETE ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT REFERENCES ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT TRIGGER ON TABLE "public"."pipeline_stages" TO "service_role";

GRANT SELECT ON TABLE "public"."pipeline_stages" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_documents" TO "service_role";

GRANT SELECT ON TABLE "public"."project_documents" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_documents" TO "service_role";

GRANT DELETE ON TABLE "public"."project_documents" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_documents" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_documents" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_documents" TO "service_role";

GRANT INSERT ON TABLE "public"."project_documents" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_documents" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_documents" TO "authenticated";

GRANT DELETE ON TABLE "public"."project_documents" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_document_folders" TO "service_role";

GRANT SELECT ON TABLE "public"."project_document_folders" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_document_folders" TO "service_role";

GRANT DELETE ON TABLE "public"."project_document_folders" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_document_folders" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_document_folders" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_document_folders" TO "service_role";

GRANT INSERT ON TABLE "public"."project_document_folders" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_document_folders" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_document_folders" TO "authenticated";

GRANT DELETE ON TABLE "public"."project_document_folders" TO "authenticated";

GRANT INSERT ON TABLE "public"."proposal_templates" TO "service_role";

GRANT SELECT ON TABLE "public"."proposal_templates" TO "service_role";

GRANT UPDATE ON TABLE "public"."proposal_templates" TO "service_role";

GRANT DELETE ON TABLE "public"."proposal_templates" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."proposal_templates" TO "service_role";

GRANT REFERENCES ON TABLE "public"."proposal_templates" TO "service_role";

GRANT TRIGGER ON TABLE "public"."proposal_templates" TO "service_role";

GRANT SELECT ON TABLE "public"."proposal_templates" TO "authenticated";

GRANT DELETE ON TABLE "public"."proposal_templates" TO "authenticated";

GRANT SELECT ON TABLE "public"."quotes" TO "authenticated";

GRANT INSERT ON TABLE "public"."quotes" TO "service_role";

GRANT SELECT ON TABLE "public"."quotes" TO "service_role";

GRANT UPDATE ON TABLE "public"."quotes" TO "service_role";

GRANT DELETE ON TABLE "public"."quotes" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."quotes" TO "service_role";

GRANT REFERENCES ON TABLE "public"."quotes" TO "service_role";

GRANT TRIGGER ON TABLE "public"."quotes" TO "service_role";

GRANT INSERT ON TABLE "public"."change_orders" TO "service_role";

GRANT SELECT ON TABLE "public"."change_orders" TO "service_role";

GRANT UPDATE ON TABLE "public"."change_orders" TO "service_role";

GRANT DELETE ON TABLE "public"."change_orders" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."change_orders" TO "service_role";

GRANT REFERENCES ON TABLE "public"."change_orders" TO "service_role";

GRANT TRIGGER ON TABLE "public"."change_orders" TO "service_role";

GRANT SELECT ON TABLE "public"."change_orders" TO "authenticated";

GRANT INSERT ON TABLE "public"."invoices" TO "service_role";

GRANT SELECT ON TABLE "public"."invoices" TO "service_role";

GRANT UPDATE ON TABLE "public"."invoices" TO "service_role";

GRANT DELETE ON TABLE "public"."invoices" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."invoices" TO "service_role";

GRANT REFERENCES ON TABLE "public"."invoices" TO "service_role";

GRANT TRIGGER ON TABLE "public"."invoices" TO "service_role";

GRANT SELECT ON TABLE "public"."invoices" TO "authenticated";

GRANT INSERT ON TABLE "public"."invoice_payments" TO "service_role";

GRANT SELECT ON TABLE "public"."invoice_payments" TO "service_role";

GRANT UPDATE ON TABLE "public"."invoice_payments" TO "service_role";

GRANT DELETE ON TABLE "public"."invoice_payments" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."invoice_payments" TO "service_role";

GRANT REFERENCES ON TABLE "public"."invoice_payments" TO "service_role";

GRANT TRIGGER ON TABLE "public"."invoice_payments" TO "service_role";

GRANT SELECT ON TABLE "public"."invoice_payments" TO "authenticated";

GRANT INSERT ON TABLE "public"."appointments" TO "service_role";

GRANT SELECT ON TABLE "public"."appointments" TO "service_role";

GRANT UPDATE ON TABLE "public"."appointments" TO "service_role";

GRANT DELETE ON TABLE "public"."appointments" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."appointments" TO "service_role";

GRANT REFERENCES ON TABLE "public"."appointments" TO "service_role";

GRANT TRIGGER ON TABLE "public"."appointments" TO "service_role";

GRANT SELECT ON TABLE "public"."appointments" TO "authenticated";

GRANT SELECT ON TABLE "public"."contacts" TO "authenticated";

GRANT INSERT ON TABLE "public"."contacts" TO "service_role";

GRANT SELECT ON TABLE "public"."contacts" TO "service_role";

GRANT UPDATE ON TABLE "public"."contacts" TO "service_role";

GRANT DELETE ON TABLE "public"."contacts" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."contacts" TO "service_role";

GRANT REFERENCES ON TABLE "public"."contacts" TO "service_role";

GRANT TRIGGER ON TABLE "public"."contacts" TO "service_role";

GRANT INSERT ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT SELECT ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT UPDATE ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT DELETE ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT REFERENCES ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT TRIGGER ON TABLE "public"."message_opt_outs" TO "service_role";

GRANT SELECT ON TABLE "public"."leads" TO "authenticated";

GRANT INSERT ON TABLE "public"."leads" TO "service_role";

GRANT SELECT ON TABLE "public"."leads" TO "service_role";

GRANT UPDATE ON TABLE "public"."leads" TO "service_role";

GRANT DELETE ON TABLE "public"."leads" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."leads" TO "service_role";

GRANT REFERENCES ON TABLE "public"."leads" TO "service_role";

GRANT TRIGGER ON TABLE "public"."leads" TO "service_role";

GRANT INSERT ON TABLE "public"."outbound_messages" TO "service_role";

GRANT SELECT ON TABLE "public"."outbound_messages" TO "service_role";

GRANT UPDATE ON TABLE "public"."outbound_messages" TO "service_role";

GRANT DELETE ON TABLE "public"."outbound_messages" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."outbound_messages" TO "service_role";

GRANT REFERENCES ON TABLE "public"."outbound_messages" TO "service_role";

GRANT TRIGGER ON TABLE "public"."outbound_messages" TO "service_role";

GRANT SELECT ON TABLE "public"."outbound_messages" TO "authenticated";

GRANT INSERT ON TABLE "private"."integration_events" TO "service_role";

GRANT SELECT ON TABLE "private"."integration_events" TO "service_role";

GRANT UPDATE ON TABLE "private"."integration_events" TO "service_role";

GRANT DELETE ON TABLE "private"."integration_events" TO "service_role";

GRANT TRUNCATE ON TABLE "private"."integration_events" TO "service_role";

GRANT REFERENCES ON TABLE "private"."integration_events" TO "service_role";

GRANT TRIGGER ON TABLE "private"."integration_events" TO "service_role";

GRANT INSERT ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT SELECT ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT UPDATE ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT DELETE ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT REFERENCES ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT TRIGGER ON TABLE "public"."drip_enrollments" TO "service_role";

GRANT INSERT ON TABLE "public"."drip_steps" TO "service_role";

GRANT SELECT ON TABLE "public"."drip_steps" TO "service_role";

GRANT UPDATE ON TABLE "public"."drip_steps" TO "service_role";

GRANT DELETE ON TABLE "public"."drip_steps" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."drip_steps" TO "service_role";

GRANT REFERENCES ON TABLE "public"."drip_steps" TO "service_role";

GRANT TRIGGER ON TABLE "public"."drip_steps" TO "service_role";

GRANT SELECT ON TABLE "public"."drip_steps" TO "authenticated";

GRANT SELECT ON TABLE "public"."app_config" TO "authenticated";

GRANT SELECT ON TABLE "public"."app_config" TO "anon";

GRANT INSERT ON TABLE "public"."app_config" TO "service_role";

GRANT SELECT ON TABLE "public"."app_config" TO "service_role";

GRANT UPDATE ON TABLE "public"."app_config" TO "service_role";

GRANT DELETE ON TABLE "public"."app_config" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."app_config" TO "service_role";

GRANT REFERENCES ON TABLE "public"."app_config" TO "service_role";

GRANT TRIGGER ON TABLE "public"."app_config" TO "service_role";

GRANT SELECT ON TABLE "public"."employees" TO "authenticated";

GRANT INSERT ON TABLE "public"."employees" TO "service_role";

GRANT SELECT ON TABLE "public"."employees" TO "service_role";

GRANT UPDATE ON TABLE "public"."employees" TO "service_role";

GRANT DELETE ON TABLE "public"."employees" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."employees" TO "service_role";

GRANT REFERENCES ON TABLE "public"."employees" TO "service_role";

GRANT TRIGGER ON TABLE "public"."employees" TO "service_role";

GRANT SELECT ON TABLE "public"."push_tokens" TO "authenticated";

GRANT INSERT ON TABLE "public"."push_tokens" TO "service_role";

GRANT SELECT ON TABLE "public"."push_tokens" TO "service_role";

GRANT UPDATE ON TABLE "public"."push_tokens" TO "service_role";

GRANT DELETE ON TABLE "public"."push_tokens" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."push_tokens" TO "service_role";

GRANT REFERENCES ON TABLE "public"."push_tokens" TO "service_role";

GRANT TRIGGER ON TABLE "public"."push_tokens" TO "service_role";

GRANT SELECT ON TABLE "public"."time_entries" TO "authenticated";

GRANT INSERT ON TABLE "public"."time_entries" TO "service_role";

GRANT SELECT ON TABLE "public"."time_entries" TO "service_role";

GRANT UPDATE ON TABLE "public"."time_entries" TO "service_role";

GRANT DELETE ON TABLE "public"."time_entries" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."time_entries" TO "service_role";

GRANT REFERENCES ON TABLE "public"."time_entries" TO "service_role";

GRANT TRIGGER ON TABLE "public"."time_entries" TO "service_role";

GRANT SELECT ON TABLE "public"."time_entry_events" TO "authenticated";

GRANT INSERT ON TABLE "public"."time_entry_events" TO "service_role";

GRANT SELECT ON TABLE "public"."time_entry_events" TO "service_role";

GRANT UPDATE ON TABLE "public"."time_entry_events" TO "service_role";

GRANT DELETE ON TABLE "public"."time_entry_events" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."time_entry_events" TO "service_role";

GRANT REFERENCES ON TABLE "public"."time_entry_events" TO "service_role";

GRANT TRIGGER ON TABLE "public"."time_entry_events" TO "service_role";

GRANT INSERT ON TABLE "public"."employee_pay_rates" TO "authenticated";

GRANT SELECT ON TABLE "public"."employee_pay_rates" TO "authenticated";

GRANT UPDATE ON TABLE "public"."employee_pay_rates" TO "authenticated";

GRANT INSERT ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT SELECT ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT UPDATE ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT DELETE ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT REFERENCES ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT TRIGGER ON TABLE "public"."employee_pay_rates" TO "service_role";

GRANT SELECT ON TABLE "public"."employee_location_points" TO "authenticated";

GRANT INSERT ON TABLE "public"."employee_location_points" TO "service_role";

GRANT SELECT ON TABLE "public"."employee_location_points" TO "service_role";

GRANT UPDATE ON TABLE "public"."employee_location_points" TO "service_role";

GRANT DELETE ON TABLE "public"."employee_location_points" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."employee_location_points" TO "service_role";

GRANT REFERENCES ON TABLE "public"."employee_location_points" TO "service_role";

GRANT TRIGGER ON TABLE "public"."employee_location_points" TO "service_role";

GRANT SELECT ON TABLE "public"."employee_tracking_status" TO "authenticated";

GRANT INSERT ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT SELECT ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT UPDATE ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT DELETE ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT REFERENCES ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT TRIGGER ON TABLE "public"."employee_tracking_status" TO "service_role";

GRANT SELECT ON TABLE "public"."location_alerts" TO "authenticated";

GRANT INSERT ON TABLE "public"."location_alerts" TO "service_role";

GRANT SELECT ON TABLE "public"."location_alerts" TO "service_role";

GRANT UPDATE ON TABLE "public"."location_alerts" TO "service_role";

GRANT DELETE ON TABLE "public"."location_alerts" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."location_alerts" TO "service_role";

GRANT REFERENCES ON TABLE "public"."location_alerts" TO "service_role";

GRANT TRIGGER ON TABLE "public"."location_alerts" TO "service_role";

GRANT SELECT ON TABLE "public"."job_assignments" TO "authenticated";

GRANT INSERT ON TABLE "public"."job_assignments" TO "service_role";

GRANT SELECT ON TABLE "public"."job_assignments" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_assignments" TO "service_role";

GRANT DELETE ON TABLE "public"."job_assignments" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_assignments" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_assignments" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_assignments" TO "service_role";

GRANT SELECT ON TABLE "public"."job_tasks" TO "authenticated";

GRANT INSERT ON TABLE "public"."job_tasks" TO "service_role";

GRANT SELECT ON TABLE "public"."job_tasks" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_tasks" TO "service_role";

GRANT DELETE ON TABLE "public"."job_tasks" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_tasks" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_tasks" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_tasks" TO "service_role";

GRANT SELECT ON TABLE "public"."job_issues" TO "authenticated";

GRANT INSERT ON TABLE "public"."job_issues" TO "service_role";

GRANT SELECT ON TABLE "public"."job_issues" TO "service_role";

GRANT UPDATE ON TABLE "public"."job_issues" TO "service_role";

GRANT DELETE ON TABLE "public"."job_issues" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."job_issues" TO "service_role";

GRANT REFERENCES ON TABLE "public"."job_issues" TO "service_role";

GRANT TRIGGER ON TABLE "public"."job_issues" TO "service_role";

GRANT INSERT ON TABLE "public"."project_document_templates" TO "service_role";

GRANT SELECT ON TABLE "public"."project_document_templates" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_document_templates" TO "service_role";

GRANT DELETE ON TABLE "public"."project_document_templates" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_document_templates" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_document_templates" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_document_templates" TO "service_role";

GRANT INSERT ON TABLE "public"."project_document_templates" TO "authenticated";

GRANT SELECT ON TABLE "public"."project_document_templates" TO "authenticated";

GRANT UPDATE ON TABLE "public"."project_document_templates" TO "authenticated";

GRANT DELETE ON TABLE "public"."project_document_templates" TO "authenticated";

GRANT INSERT ON TABLE "public"."deal_settings" TO "service_role";

GRANT SELECT ON TABLE "public"."deal_settings" TO "service_role";

GRANT UPDATE ON TABLE "public"."deal_settings" TO "service_role";

GRANT DELETE ON TABLE "public"."deal_settings" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."deal_settings" TO "service_role";

GRANT REFERENCES ON TABLE "public"."deal_settings" TO "service_role";

GRANT TRIGGER ON TABLE "public"."deal_settings" TO "service_role";

GRANT SELECT ON TABLE "public"."deal_settings" TO "authenticated";

GRANT INSERT ON TABLE "public"."project_notes" TO "service_role";

GRANT SELECT ON TABLE "public"."project_notes" TO "service_role";

GRANT UPDATE ON TABLE "public"."project_notes" TO "service_role";

GRANT DELETE ON TABLE "public"."project_notes" TO "service_role";

GRANT TRUNCATE ON TABLE "public"."project_notes" TO "service_role";

GRANT REFERENCES ON TABLE "public"."project_notes" TO "service_role";

GRANT TRIGGER ON TABLE "public"."project_notes" TO "service_role";

GRANT SELECT ON TABLE "public"."project_notes" TO "authenticated";

ALTER DEFAULT PRIVILEGES IN SCHEMA public, private REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

INSERT INTO storage.buckets (id,name,public,file_size_limit) VALUES
 ('project-documents','project-documents',false,52428800),
 ('document-assets','document-assets',true,26214400),
 ('message-attachments','message-attachments',false,26214400)
 ON CONFLICT (id) DO NOTHING;

INSERT INTO public.app_config (id,schema_version,minimum_mobile_version,settings) VALUES ('default',2,'0.0.0','{}'::jsonb) ON CONFLICT (id) DO NOTHING;

SET check_function_bodies = true;
