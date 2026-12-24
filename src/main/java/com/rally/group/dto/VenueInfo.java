package com.rally.group.dto;

import java.util.Objects;

/** A snapshot of a selected place; legacy/manual entries have no snapshot. */
public final class VenueInfo {
    public String placeId, name, address, venueType;
    public Double latitude, longitude;

    @Override
    public boolean equals(Object value) {
        if (!(value instanceof VenueInfo)) return false;
        VenueInfo other = (VenueInfo) value;
        return Objects.equals(placeId, other.placeId) && Objects.equals(name, other.name)
                && Objects.equals(address, other.address) && Objects.equals(venueType, other.venueType)
                && Objects.equals(latitude, other.latitude) && Objects.equals(longitude, other.longitude);
    }

    @Override
    public int hashCode() {
        return Objects.hash(placeId, name, address, venueType, latitude, longitude);
    }
}
