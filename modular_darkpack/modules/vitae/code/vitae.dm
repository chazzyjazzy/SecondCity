/datum/reagent/blood/vitae
	name = "Thick blood"
	self_consuming = TRUE
	metabolization_rate = 100 * REAGENTS_METABOLISM // Vitae is supposed to instantly be consumed by the organism.

/// weakrefs to everyone whose vitae is mixed into this
/datum/reagent/blood/vitae/proc/get_donors(list/vitae_data)
	if(length(vitae_data?["donors"]))
		return vitae_data["donors"]
	return vitae_data?["donor"] ? list(vitae_data["donor"]) : list()

/datum/reagent/blood/vitae/on_merge(list/mix_data, amount)
	// vitae someone already drank doesnt count towards their next drink
	var/list/donors = data?["drunk"] ? list() : get_donors(data)
	donors = donors | get_donors(mix_data)
	. = ..()
	if(!length(donors))
		return
	data = data ? data.Copy() : list()
	data["donor"] = donors[1]
	data["donors"] = donors
	data["drunk"] = FALSE

/datum/reagent/blood/vitae/expose_mob(mob/living/exposed_mob, methods, reac_volume, show_message, touch_protection)
	. = ..()

	if(!ishuman(exposed_mob)) //We do not have vitae implementations for non-human mobs.
		return
	var/mob/living/carbon/human/victim = exposed_mob
	var/list/mob/living/carbon/human/donors = list()
	for(var/datum/weakref/donor_ref as anything in get_donors(data))
		var/mob/living/carbon/human/donor = donor_ref.resolve()
		if(ishuman(donor) && donor != victim)
			donors += donor
	var/mob/living/carbon/human/embracer = length(donors) ? donors[1] : null

	if(methods & INGEST)
		if(data)
			data["drunk"] = TRUE
		if(get_splat_with_vitae(victim))
			//100u of vitae = 1bp, keeping consistent w/ give vitae action. 200u of normal blood = 1 bp
			victim.adjust_blood_pool(reac_volume * 0.01)

	if(get_kindred_splat(victim)) //Are we a kindred species?
		if(methods & INGEST)
			for(var/mob/living/carbon/human/donor as anything in donors)
				victim.blood_bond(donor)
		return

	if(ismundane(victim) || get_ghoul_splat(victim) || get_shifter_splat(victim))
		if(victim.stat == DEAD)
			if(!embracer)
				return
			if(get_shifter_splat(victim))
				embracer.attempt_abomination_embrace(victim, (usr == embracer) ? null : usr)
				victim.trigger_kindred_frenzy()
			else
				embracer.attempt_embrace_target(victim, (usr == embracer) ? null : usr)
			return
		else if (get_ghoul_splat(victim))
			if(!(methods & INGEST))
				return
			if(!embracer)
				victim.send_ghoul_vitae_consumption_message()
			for(var/mob/living/carbon/human/donor as anything in donors)
				victim.send_ghoul_vitae_consumption_message(donor)
		else
			if(get_shifter_splat(victim))
				victim.attempt_fera_ghoul(embracer, reac_volume)
			else
				victim.ghoulificate(embracer)
				for(var/mob/living/carbon/human/donor as anything in donors - embracer)
					victim.send_ghoul_vitae_consumption_message(donor)
				victim.prompt_permanent_ghouling()
			return



/datum/reagent/blood/vitae/on_mob_life(mob/living/carbon/affected_mob, seconds_per_tick, times_fired)
	. = ..()
	if(get_ghoul_splat(affected_mob) || get_kindred_splat(affected_mob))
		affected_mob.adjust_blood_pool(metabolization_rate * 0.005 * seconds_per_tick)
