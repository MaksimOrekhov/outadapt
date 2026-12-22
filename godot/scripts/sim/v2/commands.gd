extends RefCounted

# Closed vocabulary. Internal events (leaks, completion, rewards) are never inputs.
const PLACE := "place_ballista"
const START := "start_wave"
const ACCEPT := "accept_offer"
