-- Corrige release_credit_reservation: o CASE devolvia text e a coluna status
-- é do tipo credit_reservation_status, então toda devolução de créditos
-- falhava ("column status is of type credit_reservation_status but
-- expression is of type text"). As reservas só voltavam pelo TTL.
CREATE OR REPLACE FUNCTION public.release_credit_reservation(p_reservation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_res public.credit_reservations%ROWTYPE;
BEGIN
  SELECT *
  INTO v_res
  FROM public.credit_reservations
  WHERE id = p_reservation_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'reservation_not_found';
  END IF;

  IF v_res.status = 'pending' THEN
    UPDATE public.credit_reservations
    SET
      status = (CASE WHEN v_res.reserved_until <= now() THEN 'expired' ELSE 'released' END)::public.credit_reservation_status,
      failure_reason = COALESCE(
        p_reason,
        CASE WHEN v_res.reserved_until <= now() THEN 'reservation_ttl_expired' ELSE 'released_by_handler' END
      ),
      updated_at = now()
    WHERE id = v_res.id;
  END IF;
END;
$function$;
