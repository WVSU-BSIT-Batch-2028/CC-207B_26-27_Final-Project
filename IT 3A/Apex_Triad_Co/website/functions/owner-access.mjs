export async function authorizeOwner(authorization, {
  verifyIdToken,
  getRole,
  reportError = () => {}
}) {
  const match = /^Bearer ([^\s]+)$/i.exec(authorization || '');
  if (!match) {
    return { status: 401, error: 'Firebase sign-in is required.' };
  }

  let claims;
  try {
    claims = await verifyIdToken(match[1], true);
  } catch (error) {
    if (typeof error?.code === 'string' && error.code.startsWith('auth/')) {
      return {
        status: 401,
        error: 'Firebase sign-in is invalid or expired.'
      };
    }
    reportError('Firebase token verification failed.', error);
    return {
      status: 503,
      error: 'Identity verification is temporarily unavailable.'
    };
  }

  if (typeof claims?.uid !== 'string' || !claims.uid) {
    return { status: 401, error: 'Firebase sign-in is invalid or expired.' };
  }

  let role;
  try {
    role = await getRole(claims.uid);
  } catch (error) {
    reportError('Could not load the Firebase owner role.', error);
    return {
      status: 503,
      error: 'Owner authorization is temporarily unavailable.'
    };
  }

  if (role !== 'owner') {
    return { status: 403, error: 'Owner access is required.' };
  }

  return { uid: claims.uid };
}

export function createOwnerAccessHandler(dependencies) {
  return async (request, response) => {
    if (request.method !== 'POST') {
      response.set('Allow', 'POST');
      return response.status(405).json({ error: 'Method not allowed.' });
    }

    const result = await authorizeOwner(
      request.get('authorization'),
      dependencies
    );
    if (result.status) {
      return response.status(result.status).json({ error: result.error });
    }
    return response.status(200).json({ ok: true, uid: result.uid });
  };
}
