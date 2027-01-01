/**
 * The profile details signed-in people may see about each other. Email addresses are
 * left out, and the database refuses to return them, so selecting * on profiles fails.
 * Your own email comes from the signed-in user instead.
 */
export const PROFILE_COLUMNS = 'id, role, full_name, avatar_url, school_year, major, verified, created_at'
