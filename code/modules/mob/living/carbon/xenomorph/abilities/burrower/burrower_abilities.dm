// Burrower Abilities

// Burrow

#define BURROWING_TIME 7 SECONDS

/datum/action/xeno_action/activable/burrow
	ability_stats_type = /datum/xeno_ability_stats/burrow
	ability_description = "Burrow underground to move unseen, or resurface to strike and trample opponents on you."
	name = "Burrow"
	action_icon_state = "agility_on"
	macro_path = /datum/action/xeno_action/verb/verb_burrow
	action_type = XENO_ACTION_CLICK
	ability_primacy = XENO_PRIMARY_ACTION_3
	xeno_cooldown = 2.5 SECONDS // window of vulnerability

	// Stats
	/// How long burrowing lasts.
	var/burrow_duration = BURROWING_TIME
	/// How long the timer for going into burrow state is.
	var/burrowing_timer = 1.5 SECONDS
	/// Multiplier applied to the above for hard areas to enter (primarily the ship map)
	var/metal_burrow_mult = 3
	/// The stun applied to targets on top of you when unburrowed. Not in stats because i couldn't think of concise, clear wording
	var/stun_on_unburrow = 1.5

	// Burrow checks
	/// If we are manually unburrowing - prevents other unburrow calls from going through, but sets the next var
	var/currently_unburrowing
	/// If an unburrow call passed while above was TRUE, used in do_after if failed to see if we continue or not.
	var/delayed_unburrow

#undef BURROWING_TIME

XENO_ABILITY_STATS(burrow, datum/action/xeno_action/activable/burrow)
	var/cooldown = /datum/action/xeno_action/activable/burrow::xeno_cooldown
	var/duration = /datum/action/xeno_action/activable/burrow::burrow_duration
	var/burrowing_timer = /datum/action/xeno_action/activable/burrow::burrowing_timer
	var/metal_burrow_mult = /datum/action/xeno_action/activable/burrow::metal_burrow_mult
	return list(
		XENO_STAT_VALUE("Underground duration", duration DECISECONDS_TO_SECONDS, null, "s."),
		XENO_STAT_VALUE("Burrow cooldown", cooldown DECISECONDS_TO_SECONDS, null, "s."),
		XENO_STAT_VALUE("Burrowing time", burrowing_timer DECISECONDS_TO_SECONDS, null, "s."),
		XENO_STAT_VALUE("Burrowing time on dense ground", burrowing_timer * metal_burrow_mult DECISECONDS_TO_SECONDS, null, "s."),
	)

/datum/action/xeno_action/activable/burrow/use_ability(atom/A)
	var/mob/living/carbon/xenomorph/xenomorph = owner

	if(HAS_TRAIT(xenomorph, TRAIT_ABILITY_BURROWED))
		burrow_off(manual_unburrow = TRUE)
		return

	if(!action_cooldown_check())
		return

	burrow()
	//start_duration_display(burrow_duration)
	return ..()

/datum/action/xeno_action/activable/burrow/proc/burrow()
	var/mob/living/carbon/xenomorph/xenomorph = owner
	if(!xenomorph.check_state())
		return

	if(xenomorph.is_ventcrawling || xenomorph.action_busy)
		return

	var/turf/current_turf = get_turf(xenomorph)
	if(!current_turf)
		return

	var/area/current_area = get_area(current_turf)
	var/dig_mult = 1
	if((current_area.flags_area & AREA_NOBURROW) || (istype(current_area, /area/forward_base) && SSmapping.level_trait(current_turf.z, ZTRAIT_DOWN)))
		to_chat(xenomorph, SPAN_XENODANGER("You scrape around, but it's slow and difficult in this area!"))
		dig_mult = metal_burrow_mult
		return

	if(istype(current_turf, /turf/open/floor/almayer/research/containment) || istype(current_turf, /turf/closed/wall/almayer/research/containment))
		to_chat(xenomorph, SPAN_XENOWARNING("We can't escape this cell!"))
		return

	if(xenomorph.clone) //Prevents burrowing on stairs
		to_chat(xenomorph, SPAN_XENOWARNING("We can't burrow here!"))
		return

	to_chat(xenomorph, SPAN_XENOWARNING("We begin burrowing ourselves into the ground."))
	if(!do_after(xenomorph, burrowing_timer * dig_mult, INTERRUPT_MOVED, BUSY_ICON_HOSTILE))
		return
	// TODO Make immune to all damage here.
	to_chat(xenomorph, SPAN_XENOWARNING("We burrow ourselves into the ground."))
	QDEL_NULL(xenomorph.observed_atom)
	xenomorph.invisibility = 101
	xenomorph.alpha = 100

	new /obj/effect/overlay/temp/smoke_plume(get_turf(xenomorph))
	xenomorph.flags_can_pass_all_temp = PASS_ALL
	xenomorph.flags_pass_temp = PASS_ALL
	RegisterSignal(xenomorph, COMSIG_MOVABLE_TURF_ENTERED, PROC_REF(handle_burrow_movement))
	xenomorph.ability_speed_modifier += XENO_SPEED_BURROW_DEBUFF

	var/mob/living/carbon/human/hauled = xenomorph.hauled_mob?.resolve()

	if(hauled)
		hauled.forceMove(xenomorph)

	xenomorph.add_traits(list(TRAIT_ABILITY_BURROWED, TRAIT_UNDENSE), TRAIT_SOURCE_ABILITY("Burrow"))
	playsound(xenomorph.loc, 'sound/effects/burrowing_b.ogg', 25)
	xenomorph.update_icons()
	addtimer(CALLBACK(src, PROC_REF(burrow_off)), burrow_duration)

/datum/action/xeno_action/activable/burrow/proc/handle_burrow_movement()
	SIGNAL_HANDLER
	var/mob/living/carbon/xenomorph/xenomorph = owner

	var/turf/burrower_loc = xenomorph.loc
	var/area/burrower_area = get_area(xenomorph)
	if((burrower_area.flags_area & AREA_NOBURROW) || is_blocked_turf(burrower_loc, TRUE))
		to_chat(xenomorph, SPAN_WARNING("It's hard to scrape around in this dense area."))
		xenomorph.next_move_slowdown = xenomorph.next_move_slowdown + (SLOWDOWN_AMT_GREENFIRE)

	var/obj/effect/alien/weeds/nearby_weeds = locate() in burrower_loc
	if(nearby_weeds && HIVE_ALLIED_TO_HIVE(nearby_weeds.hivenumber, xenomorph.hivenumber))
		nearby_weeds.update_icon()
	else
		var/obj/effect/decal/cleanable/dirt_type = pick(/obj/effect/decal/cleanable/dirt, /obj/effect/decal/cleanable/dirt/alt_dirt)
		new dirt_type(burrower_loc)

// do we need this?
/datum/action/xeno_action/activable/burrow/proc/on_unburrow_cancel(timerid)
	SIGNAL_HANDLER
	deltimer(timerid)
	currently_unburrowing = FALSE

/datum/action/xeno_action/activable/burrow/proc/warning_dirt_puff()
	var/mob/living/carbon/xenomorph/xenomorph = owner
	new /obj/effect/overlay/temp/smoke_plume(get_turf(xenomorph))
	return

/datum/action/xeno_action/activable/burrow/proc/burrow_off(manual_unburrow = FALSE)
	var/mob/living/carbon/xenomorph/xenomorph = owner

	// Already out of it
	if(!HAS_TRAIT(xenomorph, TRAIT_ABILITY_BURROWED))
		return

	// We are busy with below if, shush
	if(currently_unburrowing)
		delayed_unburrow = TRUE
		return

	// Manual unburrows take time.
	if(manual_unburrow)
		// Summon a puff of dirt 0.5 seconds before manually arising for quick-thinking victims.
		var/timerid = addtimer(CALLBACK(src, PROC_REF(warning_dirt_puff)), 1 SECONDS, TIMER_STOPPABLE)
		// Set this to true to prevent the timer from disabling this for a bit
		currently_unburrowing = TRUE
		// On cancelling, destroy the timer and remove the trait.
		//RegisterSignal(xenomorph, "COMSIG_XENOMORPH_CANCEL_UNBURROW", PROC_REF(on_unburrow_cancel), timerid)
		xenomorph.balloon_alert(xenomorph, "digging out")
		if(!do_after(xenomorph, 1.5 SECONDS, INTERRUPT_MOVED))
			deltimer(timerid)
			REMOVE_TRAIT(xenomorph, "TRAIT_MANUALLY_UNBURROWING", REF(xenomorph))
			apply_cooldown_override(xeno_cooldown * 0.1)
			// Keep in the unburrowed state
			if(!delayed_unburrow)
				return
			else
				// Otherwise, proc passes
				currently_unburrowing = FALSE
				delayed_unburrow = FALSE

	currently_unburrowing = FALSE
	delayed_unburrow = FALSE

	to_chat(xenomorph, SPAN_NOTICE("We resurface."))
	xenomorph.remove_traits(list(TRAIT_ABILITY_BURROWED, TRAIT_UNDENSE, TRAIT_IMMOBILIZED), TRAIT_SOURCE_ABILITY("Burrow"))
	xenomorph.invisibility = FALSE
	xenomorph.alpha = initial(xenomorph.alpha)

	xenomorph.flags_can_pass_all_temp &= ~PASS_ALL
	xenomorph.flags_pass_temp &= ~PASS_ALL
	UnregisterSignal(xenomorph, COMSIG_MOVABLE_TURF_ENTERED)
	xenomorph.ability_speed_modifier -= XENO_SPEED_BURROW_DEBUFF

	var/mob/living/carbon/human/hauled = xenomorph.hauled_mob?.resolve()
	if(hauled)
		hauled.forceMove(xenomorph.loc)

	playsound(xenomorph.loc, 'sound/effects/burrowoff.ogg', 25)
	for(var/mob/living/carbon/mob in xenomorph.loc)
		if(!xenomorph.can_not_harm(mob))
			mob.apply_effect(stun_on_unburrow, WEAKEN)
			to_chat(mob, SPAN_HIGHDANGER("You're trampled by [xenomorph]!"))
			to_chat(xenomorph, SPAN_XENODANGER("You trample [mob] as you dig out of [get_turf(xenomorph)]!"))

	xenomorph.update_icons()
	apply_cooldown()

/datum/action/xeno_action/onclick/rupture
	ability_stats_type = /datum/xeno_ability_stats/rupture
	ability_description = "Quickly emerge from burrowing in a burst of powerful spikes that impale and root nearby enemies."
	name = "Rupture"
	action_icon_state = "rupture"
	macro_path = /datum/action/xeno_action/verb/verb_rupture
	action_type = XENO_ACTION_CLICK
	ability_primacy = XENO_PRIMARY_ACTION_5
	xeno_cooldown = 25 SECONDS
	plasma_cost = 150
	var/normal_radius = 1
	var/hive_radius = 2
	var/normal_spike_damage = 15
	var/hive_spike_damage = 30
	var/normal_root_duration = 1.5 SECONDS
	var/hive_root_duration = 2.5 SECONDS

XENO_ABILITY_STATS(rupture, datum/action/xeno_action/onclick/rupture)
	return list(
		XENO_STAT_TILES(normal_radius, "Spike Radius"),
		XENO_STAT_BRUTE(normal_spike_damage, "Spike Damage"),
		XENO_STAT_CONTROL_DURATION(normal_root_duration, "Spike Root"),
		XENO_STAT_TILES(hive_radius, "Hiveweeds Spike Radius"),
		XENO_STAT_BRUTE(hive_spike_damage, "Hiveweeds Spike Damage"),
		XENO_STAT_CONTROL_DURATION(hive_root_duration, "Hiveweeds Spike Root"),
	)

/datum/action/xeno_action/onclick/rupture/use_ability(atom/target)
	var/mob/living/carbon/xenomorph/xenomorph = owner
	var/turf/xeno_turf = get_turf(xenomorph)

	if(!action_cooldown_check())
		return

	if(!HAS_TRAIT(xenomorph, TRAIT_ABILITY_BURROWED))
		to_chat(xenomorph, SPAN_XENONOTICE("You can only use this ability while burrowed."))
		return

	if(is_blocked_turf(xeno_turf, TRUE))
		to_chat(xenomorph, SPAN_XENOWARNING("You can't emerge from this dense spot!"))
		return

	if(!check_and_use_plasma_owner(plasma_cost))
		to_chat(xenomorph, SPAN_XENOWARNING("You don't have the plasma to secrete the spikes for this."))
		return

	var/datum/action/xeno_action/activable/burrow/burrow_act = get_action(xenomorph, /datum/action/xeno_action/activable/burrow)
	burrow_act.burrow_off()

	var/list/turf/turfs_to_spike
	var/enhanced_spikes = (xeno_turf.weeds.weed_strength >= WEED_LEVEL_HIVE)
	for(var/turf/spikable_turf in orange(enhanced_spikes ? 2 : 1, owner))
		if(is_blocked_turf(spikable_turf, TRUE))
			continue
		LAZYADD(turfs_to_spike, spikable_turf)

	for(var/turf/spiking_turf in turfs_to_spike)
		if(get_dist(spiking_turf, owner) > 1)
			// Delayed for aura
			addtimer(CALLBACK(src, PROC_REF(rupture_turf), spiking_turf, enhanced_spikes), 0.2 SECONDS)
		else
			rupture_turf(spiking_turf, enhanced_spikes)

	apply_cooldown()

	return ..()

/datum/action/xeno_action/onclick/rupture/proc/rupture_turf(turf/spiking_turf, enhanced_spikes = FALSE)
	var/mob/living/carbon/xenomorph/xenomorph = owner

	var/obj/effect/alien/resin/spike/burrower/temp_spike = new(spiking_turf, xenomorph.hive.hivenumber)
	QDEL_IN(temp_spike, 0.5 SECONDS)

	for(var/mob/living/creature in spiking_turf)
		if(xenomorph.can_not_harm(creature))
			continue
		to_chat(creature, SPAN_DANGER("Spikes burrow from the ground, impaling you!"))
		creature.apply_damage((enhanced_spikes ? hive_spike_damage : normal_spike_damage) * 0.5, BRUTE, "r_leg", sharp = TRUE)
		creature.apply_damage((enhanced_spikes ? hive_spike_damage : normal_spike_damage) * 0.5, BRUTE, "l_leg", sharp = TRUE)
		creature.emote(isxeno(creature) ? "roar" : "scream")
		creature.apply_effect(ROOT, enhanced_spikes ? hive_root_duration : normal_root_duration)
		playsound(creature, "alien_bite", enhanced_spikes ? 50 : 25, TRUE)
		animation_flash_color(creature, COLOR_RED)
		shake_camera(creature, 2, 1)

/datum/action/xeno_action/onclick/tremor
	ability_stats_type = /datum/xeno_ability_stats/tremor
	var/impact_radius = 3
	var/knockdown_duration = 1
	var/slow_duration = 1
	ability_description = "Shake the ground to disrupt the footing of nearby enemies."
	name = "Tremor (100)"
	action_icon_state = "stomp"
	macro_path = /datum/action/xeno_action/verb/verb_tremor
	action_type = XENO_ACTION_CLICK
	ability_primacy = XENO_PRIMARY_ACTION_4
	xeno_cooldown = 30 SECONDS
	plasma_cost = 100
	cooldown_message = "Our legs are no longer tired. We can shake the ground again."

XENO_ABILITY_STATS(tremor, datum/action/xeno_action/onclick/tremor)
	return list(
		XENO_STAT_TILES(impact_radius, "Radius"),
		XENO_STAT_CONTROL_LEGACY(knockdown_duration, "Knockdown"),
		XENO_STAT_VALUE("Slow", XENO_ABILITY_VALUE(ability, slow_duration) * /datum/controller/subsystem/human::wait * 0.1, "crowd_control", "s."),
	)

/datum/action/xeno_action/onclick/build_tunnel
	ability_description = "Dig a tunnel entrance that sisters can travel through."
	name = "Dig Tunnel (200)"
	action_icon_state = "build_tunnel"
	plasma_cost = 200
	macro_path = /datum/action/xeno_action/verb/verb_dig_tunnel
	action_type = XENO_ACTION_ACTIVATE //doesn't really need a macro
	xeno_cooldown =  4 MINUTES
	cooldown_message = "We are no longer exhausted. We can dig a tunnel again."
