BEGIN;

DO $$
DECLARE
    required_table TEXT;
BEGIN
    FOREACH required_table IN ARRAY ARRAY[
        'public.businesses', 'public.vehicle_inventory', 'public.vehicles',
        'public.owners', 'public.ownership_records', 'public.service_records',
        'public.repair_records', 'public.mileage_records', 'public.inspections',
        'public.documents', 'public.verification_records', 'public.audit_logs',
        'public.business_memberships', 'public.role_permissions', 'public.permissions'
    ]
    LOOP
        IF to_regclass(required_table) IS NULL THEN
            RAISE EXCEPTION 'Required relation % is missing; no tenant changes applied', required_table;
        END IF;
    END LOOP;
END
$$;

ALTER TABLE public.vehicles ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.owners ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.ownership_records ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.service_records ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.repair_records ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.mileage_records ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.inspections ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.documents ADD COLUMN IF NOT EXISTS business_id INTEGER;
ALTER TABLE public.verification_records ADD COLUMN IF NOT EXISTS business_id INTEGER;

DO $$
DECLARE
    table_name TEXT;
BEGIN
    IF EXISTS (
        SELECT 1
          FROM public.vehicles v
          JOIN public.vehicle_inventory vi USING (vehicle_id)
         WHERE v.business_id IS NOT NULL
           AND vi.business_id IS NOT NULL
           AND v.business_id <> vi.business_id
    ) THEN
        RAISE EXCEPTION 'Existing vehicle and inventory business assignments conflict; no tenant changes applied';
    END IF;

    UPDATE public.vehicles v
       SET business_id = vi.business_id
      FROM public.vehicle_inventory vi
     WHERE vi.vehicle_id = v.vehicle_id
       AND v.business_id IS NULL
       AND vi.business_id IS NOT NULL;

    IF EXISTS (
        SELECT 1
          FROM public.ownership_records ow
          JOIN public.vehicles v USING (vehicle_id)
         WHERE v.business_id IS NOT NULL
         GROUP BY ow.owner_id
        HAVING count(DISTINCT v.business_id) > 1
    ) THEN
        RAISE EXCEPTION 'An existing owner is linked to vehicles in multiple businesses; map that owner explicitly before applying tenant scoping';
    END IF;

    UPDATE public.owners o
       SET business_id = owner_scope.business_id
      FROM (
            SELECT ow.owner_id, min(v.business_id) AS business_id
              FROM public.ownership_records ow
              JOIN public.vehicles v USING (vehicle_id)
             WHERE v.business_id IS NOT NULL
             GROUP BY ow.owner_id
      ) AS owner_scope
     WHERE o.owner_id = owner_scope.owner_id
       AND o.business_id IS NULL;

    IF (SELECT count(*) FROM public.businesses WHERE is_active = TRUE) = 1 THEN
        UPDATE public.owners
           SET business_id = (
               SELECT business_id
                 FROM public.businesses
                WHERE is_active = TRUE
                ORDER BY business_id
                LIMIT 1
           )
         WHERE business_id IS NULL;
    END IF;

    FOREACH table_name IN ARRAY ARRAY[
        'ownership_records', 'service_records', 'repair_records', 'mileage_records',
        'inspections', 'documents', 'verification_records'
    ]
    LOOP
        EXECUTE format(
            'UPDATE public.%I AS record SET business_id = vehicle.business_id '
            'FROM public.vehicles AS vehicle '
            'WHERE record.vehicle_id = vehicle.vehicle_id '
            'AND record.business_id IS NULL AND vehicle.business_id IS NOT NULL',
            table_name
        );
    END LOOP;
END
$$;

UPDATE public.audit_logs AS audit
   SET business_id = scoped.business_id
  FROM (
        SELECT 'vehicle' AS entity_name, vehicle_id AS entity_id, business_id
          FROM public.vehicles
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'vehicles', vehicle_id, business_id
          FROM public.vehicles
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'vehicle_inventory', vehicle_id, business_id
          FROM public.vehicle_inventory
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'owners', owner_id, business_id
          FROM public.owners
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'ownership_records', ownership_id, business_id
          FROM public.ownership_records
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'service_records', service_id, business_id
          FROM public.service_records
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'repair_records', repair_id, business_id
          FROM public.repair_records
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'mileage_records', mileage_id, business_id
          FROM public.mileage_records
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'inspection', inspection_id, business_id
          FROM public.inspections
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'inspections', inspection_id, business_id
          FROM public.inspections
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'document', document_id, business_id
          FROM public.documents
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'documents', document_id, business_id
          FROM public.documents
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'verification', verification_id, business_id
          FROM public.verification_records
         WHERE business_id IS NOT NULL
        UNION ALL
        SELECT 'verification_records', verification_id, business_id
          FROM public.verification_records
         WHERE business_id IS NOT NULL
    ) AS scoped
 WHERE audit.business_id IS NULL
   AND lower(audit.entity_name) = scoped.entity_name
   AND audit.entity_id = scoped.entity_id;

CREATE UNIQUE INDEX IF NOT EXISTS uq_vehicles_business_vehicle_008
    ON public.vehicles (vehicle_id, business_id);
CREATE UNIQUE INDEX IF NOT EXISTS uq_owners_business_owner_008
    ON public.owners (owner_id, business_id);

DO $$
DECLARE
    table_name TEXT;
    constraint_name TEXT;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'vehicles', 'owners', 'ownership_records', 'service_records',
        'repair_records', 'mileage_records', 'inspections', 'documents',
        'verification_records'
    ]
    LOOP
        constraint_name := 'fk_' || table_name || '_business_008';
        IF NOT EXISTS (
            SELECT 1
              FROM pg_constraint
             WHERE conrelid = format('public.%I', table_name)::regclass
               AND conname = constraint_name
        ) THEN
            EXECUTE format(
                'ALTER TABLE public.%I ADD CONSTRAINT %I '
                'FOREIGN KEY (business_id) REFERENCES public.businesses (business_id) '
                'ON DELETE RESTRICT NOT VALID',
                table_name,
                constraint_name
            );
        END IF;
    END LOOP;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'public.vehicle_inventory'::regclass
           AND conname = 'fk_vehicle_inventory_vehicle_business_008'
    ) THEN
        ALTER TABLE public.vehicle_inventory
            ADD CONSTRAINT fk_vehicle_inventory_vehicle_business_008
            FOREIGN KEY (vehicle_id, business_id)
            REFERENCES public.vehicles (vehicle_id, business_id)
            ON DELETE RESTRICT NOT VALID;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'public.ownership_records'::regclass
           AND conname = 'fk_ownership_owner_business_008'
    ) THEN
        ALTER TABLE public.ownership_records
            ADD CONSTRAINT fk_ownership_owner_business_008
            FOREIGN KEY (owner_id, business_id)
            REFERENCES public.owners (owner_id, business_id)
            ON DELETE RESTRICT NOT VALID;
    END IF;

    FOREACH table_name IN ARRAY ARRAY[
        'ownership_records', 'service_records', 'repair_records', 'mileage_records',
        'inspections', 'documents', 'verification_records'
    ]
    LOOP
        constraint_name := 'fk_' || table_name || '_vehicle_business_008';
        IF NOT EXISTS (
            SELECT 1
              FROM pg_constraint
             WHERE conrelid = format('public.%I', table_name)::regclass
               AND conname = constraint_name
        ) THEN
            EXECUTE format(
                'ALTER TABLE public.%I ADD CONSTRAINT %I '
                'FOREIGN KEY (vehicle_id, business_id) '
                'REFERENCES public.vehicles (vehicle_id, business_id) '
                'ON DELETE RESTRICT NOT VALID',
                table_name,
                constraint_name
            );
        END IF;
    END LOOP;

    FOREACH table_name IN ARRAY ARRAY[
        'vehicles', 'owners', 'ownership_records', 'service_records',
        'repair_records', 'mileage_records', 'inspections', 'documents',
        'verification_records', 'vehicle_inventory'
    ]
    LOOP
        constraint_name := 'fk_' || table_name || '_business_008';
        IF EXISTS (
            SELECT 1 FROM pg_constraint
             WHERE conrelid = format('public.%I', table_name)::regclass
               AND conname = constraint_name
               AND NOT convalidated
        ) THEN
            EXECUTE format('ALTER TABLE public.%I VALIDATE CONSTRAINT %I', table_name, constraint_name);
        END IF;
    END LOOP;

    FOREACH table_name IN ARRAY ARRAY[
        'ownership_records', 'service_records', 'repair_records', 'mileage_records',
        'inspections', 'documents', 'verification_records'
    ]
    LOOP
        constraint_name := 'fk_' || table_name || '_vehicle_business_008';
        IF EXISTS (
            SELECT 1 FROM pg_constraint
             WHERE conrelid = format('public.%I', table_name)::regclass
               AND conname = constraint_name
               AND NOT convalidated
        ) THEN
            EXECUTE format('ALTER TABLE public.%I VALIDATE CONSTRAINT %I', table_name, constraint_name);
        END IF;
    END LOOP;

    IF EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'public.ownership_records'::regclass
           AND conname = 'fk_ownership_owner_business_008'
           AND NOT convalidated
    ) THEN
        ALTER TABLE public.ownership_records
            VALIDATE CONSTRAINT fk_ownership_owner_business_008;
    END IF;

    IF EXISTS (
        SELECT 1 FROM pg_constraint
         WHERE conrelid = 'public.vehicle_inventory'::regclass
           AND conname = 'fk_vehicle_inventory_vehicle_business_008'
           AND NOT convalidated
    ) THEN
        ALTER TABLE public.vehicle_inventory
            VALIDATE CONSTRAINT fk_vehicle_inventory_vehicle_business_008;
    END IF;
END
$$;

CREATE INDEX IF NOT EXISTS ix_vehicles_business_registration_008
    ON public.vehicles (business_id, registration_no);
CREATE INDEX IF NOT EXISTS ix_owners_business_name_008
    ON public.owners (business_id, full_name);
CREATE INDEX IF NOT EXISTS ix_ownership_business_date_008
    ON public.ownership_records (business_id, start_date DESC);
CREATE INDEX IF NOT EXISTS ix_services_business_date_008
    ON public.service_records (business_id, service_date DESC);
CREATE INDEX IF NOT EXISTS ix_repairs_business_date_008
    ON public.repair_records (business_id, repair_date DESC);
CREATE INDEX IF NOT EXISTS ix_mileage_business_date_008
    ON public.mileage_records (business_id, recorded_date DESC);
CREATE INDEX IF NOT EXISTS ix_inspections_business_date_008
    ON public.inspections (business_id, inspection_date DESC);
CREATE INDEX IF NOT EXISTS ix_documents_business_expiry_008
    ON public.documents (business_id, expiry_date);
CREATE INDEX IF NOT EXISTS ix_verifications_business_date_008
    ON public.verification_records (business_id, verification_date DESC);

CREATE OR REPLACE FUNCTION public.enforce_ledger_business_scope_008()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_context_business_id INTEGER;
    v_record_business_id INTEGER;
    v_vehicle_id INTEGER;
    v_owner_id INTEGER;
    v_owner_business_id INTEGER;
BEGIN
    v_context_business_id := NULLIF(current_setting('app.business_id', TRUE), '')::INTEGER;

    IF TG_TABLE_NAME = 'vehicles' THEN
        v_record_business_id := NEW.business_id;
        IF v_record_business_id IS NULL THEN
            v_record_business_id := v_context_business_id;
        END IF;
    ELSIF TG_TABLE_NAME = 'owners' THEN
        v_record_business_id := NEW.business_id;
        IF v_record_business_id IS NULL THEN
            v_record_business_id := v_context_business_id;
        END IF;
    ELSE
        v_vehicle_id := NEW.vehicle_id;
        SELECT business_id
          INTO v_record_business_id
          FROM public.vehicles
         WHERE vehicle_id = v_vehicle_id;
        IF v_record_business_id IS NULL THEN
            RAISE EXCEPTION 'The vehicle is not assigned to a business'
                USING ERRCODE = '23514';
        END IF;
        IF TG_TABLE_NAME = 'ownership_records' THEN
            v_owner_id := NEW.owner_id;
            SELECT business_id
              INTO v_owner_business_id
              FROM public.owners
             WHERE owner_id = v_owner_id;
            IF v_owner_business_id IS NULL OR v_owner_business_id <> v_record_business_id THEN
                RAISE EXCEPTION 'The owner and vehicle must belong to the same business'
                    USING ERRCODE = '23514';
            END IF;
        END IF;
        IF NEW.business_id IS NOT NULL AND NEW.business_id <> v_record_business_id THEN
            RAISE EXCEPTION 'The record business must match its vehicle business'
                USING ERRCODE = '23514';
        END IF;
        NEW.business_id := v_record_business_id;
    END IF;

    IF v_record_business_id IS NULL THEN
        RAISE EXCEPTION 'A business assignment is required for this record'
            USING ERRCODE = '23514';
    END IF;
    IF v_context_business_id IS NOT NULL AND v_context_business_id <> v_record_business_id THEN
        RAISE EXCEPTION 'The record is outside the active business'
            USING ERRCODE = '23514';
    END IF;
    IF TG_OP = 'UPDATE' AND OLD.business_id IS NOT NULL
       AND OLD.business_id <> v_record_business_id THEN
        RAISE EXCEPTION 'Records cannot be moved between businesses'
            USING ERRCODE = '23514';
    END IF;

    NEW.business_id := v_record_business_id;
    RETURN NEW;
END
$$;

DO $$
DECLARE
    table_name TEXT;
BEGIN
    FOREACH table_name IN ARRAY ARRAY[
        'vehicles', 'owners', 'ownership_records', 'service_records',
        'repair_records', 'mileage_records', 'inspections', 'documents',
        'verification_records', 'vehicle_inventory'
    ]
    LOOP
        EXECUTE format('DROP TRIGGER IF EXISTS trg_business_scope_008 ON public.%I', table_name);
        EXECUTE format(
            'CREATE TRIGGER trg_business_scope_008 BEFORE INSERT OR UPDATE ON public.%I '
            'FOR EACH ROW EXECUTE FUNCTION public.enforce_ledger_business_scope_008()',
            table_name
        );
    END LOOP;
END
$$;

CREATE OR REPLACE FUNCTION public.audit_ledger_row_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    row_data JSONB;
    record_id INTEGER;
    actor_id INTEGER;
    business_id_value INTEGER;
    row_vehicle_id INTEGER;
BEGIN
    actor_id := NULLIF(current_setting('app.user_id', TRUE), '')::INTEGER;

    IF TG_OP = 'DELETE' THEN
        row_data := to_jsonb(OLD) - 'password_hash';
    ELSE
        row_data := to_jsonb(NEW) - 'password_hash';
    END IF;

    record_id := (row_data ->> CASE TG_TABLE_NAME
        WHEN 'roles' THEN 'role_id'
        WHEN 'users' THEN 'user_id'
        WHEN 'owners' THEN 'owner_id'
        WHEN 'vehicles' THEN 'vehicle_id'
        WHEN 'vehicle_inventory' THEN 'vehicle_id'
        WHEN 'ownership_records' THEN 'ownership_id'
        WHEN 'service_records' THEN 'service_id'
        WHEN 'repair_records' THEN 'repair_id'
        WHEN 'mileage_records' THEN 'mileage_id'
        WHEN 'inspections' THEN 'inspection_id'
        WHEN 'documents' THEN 'document_id'
        WHEN 'verification_records' THEN 'verification_id'
    END)::INTEGER;

    business_id_value := NULLIF(row_data ->> 'business_id', '')::INTEGER;
    IF business_id_value IS NULL THEN
        row_vehicle_id := NULLIF(row_data ->> 'vehicle_id', '')::INTEGER;
        IF row_vehicle_id IS NOT NULL THEN
            SELECT business_id INTO business_id_value
              FROM public.vehicles
             WHERE vehicle_id = row_vehicle_id;
        END IF;
    END IF;
    business_id_value := COALESCE(
        business_id_value,
        NULLIF(current_setting('app.business_id', TRUE), '')::INTEGER
    );

    INSERT INTO public.audit_logs
        (business_id, user_id, action, entity_name, entity_id, details)
    VALUES (
        business_id_value,
        actor_id,
        TG_OP,
        TG_TABLE_NAME,
        record_id,
        jsonb_build_object('row', row_data)::TEXT
    );

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END
$$;

INSERT INTO public.role_permissions (role_id, permission_key)
SELECT role.role_id, grants.permission_key
  FROM (VALUES
        ('Admin', 'users.manage'),
        ('Admin', 'audit.read'),
        ('Admin', 'vehicles.manage'),
        ('Admin', 'owners.manage'),
        ('Admin', 'history.manage'),
        ('Admin', 'verification.manage'),
        ('Business Owner', 'users.manage'),
        ('Business Owner', 'audit.read'),
        ('Business Owner', 'vehicles.manage'),
        ('Business Owner', 'owners.manage'),
        ('Business Owner', 'history.manage'),
        ('Business Owner', 'verification.manage'),
        ('Manager', 'vehicles.manage'),
        ('Manager', 'owners.manage'),
        ('Manager', 'history.manage'),
        ('Manager', 'verification.manage')
  ) AS grants(role_name, permission_key)
  JOIN public.roles role ON role.role_name = grants.role_name
  JOIN public.permissions permission
    ON permission.permission_key = grants.permission_key
ON CONFLICT (role_id, permission_key) DO NOTHING;

COMMIT;

-- Rollback is additive: drop the new triggers, indexes, constraints and
-- business_id columns only after dependent application code has been reverted.
