ALTER TABLE work_reports
    DROP CONSTRAINT work_reports_before_photo_ids_check,
    ADD CONSTRAINT ck_work_reports_before_photo_count
        CHECK (jsonb_array_length(before_photo_ids) BETWEEN 2 AND 5);
