-- Add explicit next-service schedule fields without changing existing service history.
-- Existing rows remain NULL (unknown schedule) until a user records verified due details.
ALTER TABLE public.service_records
    ADD COLUMN IF NOT EXISTS next_service_due_date DATE;

ALTER TABLE public.service_records
    ADD COLUMN IF NOT EXISTS next_service_due_mileage INTEGER;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'chk_service_next_due_mileage_nonnegative'
          AND conrelid = 'public.service_records'::regclass
    ) THEN
        ALTER TABLE public.service_records
            ADD CONSTRAINT chk_service_next_due_mileage_nonnegative
            CHECK (next_service_due_mileage IS NULL OR next_service_due_mileage >= 0);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_service_due_date_business
    ON public.service_records (business_id, next_service_due_date)
    WHERE next_service_due_date IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_service_due_mileage_business
    ON public.service_records (business_id, vehicle_id, next_service_due_mileage)
    WHERE next_service_due_mileage IS NOT NULL;
