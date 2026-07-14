/**
 * Author: Bhargav
 * Purpose: Utility class used for generating secure portal access tokens.
 * Creates a random AES-based key, converts it into a hexadecimal string,
 * and returns a shortened token value for portal authentication links.
 */
public class PortalTokenUtil {

    public static String generateToken() {

        Blob randomBlob = Crypto.generateAesKey(256);

        String token =
            EncodingUtil.convertToHex(randomBlob);

        return token.substring(0,32);

    }

}