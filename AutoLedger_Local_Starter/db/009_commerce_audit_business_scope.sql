BEGIN;

DO $$
BEGIN
    IF to_regprocedure('public.phase4_audit_commerce_change()') IS NULL THEN
        RAISE EXCEPTION 'Commerce audit trigger function is missing';
    END IF;
    IF NOT EXISTS (
        SELECT 1
          FROM information_schema.columns
         WHERE table_schema = 'public'
           AND table_name = 'audit_logs'
           AND column_name = 'business_id'
    ) THEN
        RAISE EXCEPTION 'audit_logs.business_id is missing';
    END IF;
END
$$;

CREATE OR REPLACE FUNCTION public.phase4_audit_commerce_change()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_before JSONB;
    v_after JSONB;
    v_row JSONB;
    v_entity_id INTEGER;
    v_actor_id INTEGER;
    v_business_id INTEGER;
    v_action TEXT := TG_OP;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_after := to_jsonb(NEW);
        v_row := v_after;
    ELSIF TG_OP = 'UPDATE' THEN
        v_before := to_jsonb(OLD);
        v_after := to_jsonb(NEW);
        v_row := v_after;
    ELSE
        v_before := to_jsonb(OLD);
        v_row := v_before;
    END IF;

    v_entity_id := (v_row ->> CASE TG_TABLE_NAME
        WHEN 'purchases' THEN 'purchase_id'
        WHEN 'purchase_items' THEN 'purchase_item_id'
        WHEN 'sales' THEN 'sale_id'
        WHEN 'sale_items' THEN 'sale_item_id'
        WHEN 'vehicle_inventory' THEN 'vehicle_id'
        WHEN 'payments' THEN 'payment_id'
        ELSE NULL
    END)::INTEGER;

    v_actor_id := NULLIF(current_setting('app.user_id', true), '')::INTEGER;
    v_business_id := COALESCE(
        NULLIF(v_row ->> 'business_id', '')::INTEGER,
        NULLIF(current_setting('app.business_id', true), '')::INTEGER
    );

    INSERT INTO public.audit_logs
        (business_id, user_id, action, entity_name, entity_id, details)
    VALUES
        (v_business_id, v_actor_id, v_action, TG_TABLE_NAME, v_entity_id,
         jsonb_build_object('before', v_before, 'after', v_after)::TEXT);

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END
$$;

COMMIT;
