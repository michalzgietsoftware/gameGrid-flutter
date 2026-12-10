-- migration: 20251010200001_modify_audit_trigger_for_mvp.sql
-- purpose: Modify audit trigger to support MVP testing without authentication
-- ⚠️ WARNING: This is a temporary modification for MVP testing
-- affected_tables: profiles, leagues (any table using handle_audit_fields trigger)
-- special_considerations: 
--   - When auth.uid() is NULL (no authentication), the trigger will use values from the application
--   - When auth.uid() is available (authenticated user), the trigger will override with auth.uid()
--   - This allows seamless transition from MVP to production

-- Drop and recreate the audit fields function with modified logic
DROP FUNCTION IF EXISTS public.handle_audit_fields() CASCADE;

CREATE FUNCTION public.handle_audit_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = public
AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- For INSERT operations:
    -- Use auth.uid() if available (authenticated user)
    -- Otherwise, keep the values provided by the application (for MVP testing)
    IF auth.uid() IS NOT NULL THEN
      NEW.created_by := auth.uid();
      NEW.updated_by := auth.uid();
    ELSIF NEW.created_by IS NULL OR NEW.updated_by IS NULL THEN
      -- Safety check: if no auth and no values provided, raise an error
      RAISE EXCEPTION 'created_by and updated_by must be provided when not authenticated';
    END IF;
  ELSIF TG_OP = 'UPDATE' THEN
    -- For UPDATE operations:
    -- Use auth.uid() if available (authenticated user)
    -- Otherwise, keep the value provided by the application (for MVP testing)
    IF auth.uid() IS NOT NULL THEN
      NEW.updated_by := auth.uid();
    ELSIF NEW.updated_by IS NULL THEN
      -- Safety check: if no auth and no value provided, raise an error
      RAISE EXCEPTION 'updated_by must be provided when not authenticated';
    END IF;
  END IF;
  
  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION public.handle_audit_fields() IS 
'Automatically sets created_by and updated_by audit fields. 
Uses auth.uid() when available, otherwise uses values from application (MVP mode).';

-- Recreate triggers that were dropped due to CASCADE
-- Trigger for profiles table
DROP TRIGGER IF EXISTS trigger_set_audit_fields ON public.profiles;
CREATE TRIGGER trigger_set_audit_fields
BEFORE INSERT OR UPDATE ON public.profiles
FOR EACH ROW EXECUTE FUNCTION public.handle_audit_fields();

COMMENT ON TRIGGER trigger_set_audit_fields ON public.profiles IS 
'Ensures audit fields are set on profiles table changes.';

-- Trigger for leagues table
DROP TRIGGER IF EXISTS trigger_set_audit_fields ON public.leagues;
CREATE TRIGGER trigger_set_audit_fields
BEFORE INSERT OR UPDATE ON public.leagues
FOR EACH ROW EXECUTE FUNCTION public.handle_audit_fields();

COMMENT ON TRIGGER trigger_set_audit_fields ON public.leagues IS 
'Ensures audit fields are set on leagues table changes.';


