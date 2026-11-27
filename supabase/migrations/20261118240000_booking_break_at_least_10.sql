-- Default booking buffer: between visits, the drive plus a 10 minute break, so
-- whoever goes isn't walking in late from the last job. It shows (and can be
-- changed) in Settings › Leads & booking › Break between visits.

insert into private.booking_settings (org_id, buffer_minutes)
values ('fa66dad2-0401-400d-a504-dafba2ebf71b', 10)
on conflict (org_id) do update set buffer_minutes = greatest(private.booking_settings.buffer_minutes, 10), updated_at = now();
