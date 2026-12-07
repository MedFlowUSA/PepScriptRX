-- Friendly public link; existing query links and order attribution remain valid.
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM reps WHERE referral_path='/purepeptidesclara' AND rep_slug<>'CLARASANTOYO') THEN RAISE EXCEPTION 'Storefront link already assigned'; END IF;
 UPDATE reps SET referral_path='/purepeptidesclara' WHERE rep_slug='CLARASANTOYO' AND brand_id='purepeptidelabs' AND parent_rep_id=(SELECT id FROM reps WHERE rep_slug='LILY60');
 IF NOT FOUND THEN RAISE EXCEPTION 'Clara Pure rep missing'; END IF;
END $$;
