import { NextResponse } from "next/server";
import { supabaseAdmin } from "../../../../../lib/supabase-admin";
import { requireStaffSession } from "../../../../../lib/require-staff-session";
import {
  readChoiceAvailabilityCore,
  setChoiceAvailabilityCore,
} from "../../../../../lib/choice-availability";

export const dynamic = "force-dynamic";

// 18/12/2026 — il riquadro «Varianti» della sezione Menu del pannello: un tasto
// Disponibile / Esaurito per ogni proteina e ogni gusto dei dolci, che vale su
// tutti gli articoli insieme (decisione 1 di Andrea). Le regole stanno in
// `lib/choice-availability.js`, provate in tests/scelte-disponibili.test.mjs.
// Come la rotta degli articoli (`../availability`): secret key, dietro sessione
// staff.

export async function GET() {
  const { errorResponse } = await requireStaffSession();
  if (errorResponse) return errorResponse;

  const { status, body } = await readChoiceAvailabilityCore({ db: supabaseAdmin });
  return NextResponse.json(body, { status });
}

export async function POST(request) {
  const { user, errorResponse } = await requireStaffSession();
  if (errorResponse) return errorResponse;

  let payload = null;
  try {
    payload = await request.json();
  } catch {
    payload = null;
  }
  const { status, body } = await setChoiceAvailabilityCore({ user, payload, db: supabaseAdmin });
  return NextResponse.json(body, { status });
}
