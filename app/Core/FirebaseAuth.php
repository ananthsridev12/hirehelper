<?php

namespace App\Core;

class FirebaseAuth
{
    /**
     * Verifies a Firebase phone-auth ID token server-side via Google's
     * Identity Toolkit REST API -- no Firebase Admin SDK needed, so no
     * Composer dependency. Returns the Firebase user record (with
     * 'phoneNumber' and 'localId') on success, or null if the token is
     * missing, expired, or invalid, or no web API key is configured.
     */
    public static function verifyIdToken(string $idToken): ?array
    {
        $apiKey = (string) Config::get('firebase.web_api_key', '');
        if ($apiKey === '' || $idToken === '') {
            return null;
        }

        $url = 'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=' . urlencode($apiKey);
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_POSTFIELDS => json_encode(['idToken' => $idToken]),
            CURLOPT_HTTPHEADER => ['Content-Type: application/json'],
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 10,
        ]);
        $response = curl_exec($ch);
        $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($response === false || $status !== 200) {
            return null;
        }

        $data = json_decode($response, true);
        $user = $data['users'][0] ?? null;
        if (!is_array($user) || empty($user['phoneNumber'])) {
            return null;
        }

        return $user;
    }
}
