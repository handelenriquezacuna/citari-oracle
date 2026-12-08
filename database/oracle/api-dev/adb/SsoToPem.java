// SsoToPem: genera un ewallet.pem SIN contraseña a partir del cwallet.sso (auto-login) del wallet de ADB.
// Sirve cuando nadie recuerda la contraseña del wallet: python-oracledb (modo thin) la necesita para
// abrir el ewallet.pem cifrado que viene en el .zip. Lo corre `make adb-wallet-pem` dentro de la imagen
// de SQLcl (trae Java y oraclepki.jar). El PEM resultante protege la llave igual que cwallet.sso:
// solo por permisos de archivo (.secrets/ es 700 y nunca se commitea).
import java.io.*; import java.security.*; import java.security.cert.Certificate; import java.util.*;
// Uso: java SsoToPem.java <dir-wallet> [salida.pem]  (sin salida: solo cuenta entradas)
public class SsoToPem {
  static String pem(String t, byte[] b){ return "-----BEGIN "+t+"-----\n"+Base64.getMimeEncoder(64,"\n".getBytes()).encodeToString(b)+"\n-----END "+t+"-----\n"; }
  public static void main(String[] a) throws Exception {
    Security.addProvider(new oracle.security.pki.OraclePKIProvider());
    KeyStore ks = KeyStore.getInstance("SSO", "OraclePKI");
    try (InputStream in = new FileInputStream(a[0]+"/cwallet.sso")) { ks.load(in, null); }
    StringBuilder out = new StringBuilder(); int keys=0, certs=0;
    for (String al : Collections.list(ks.aliases())) {
      if (ks.isKeyEntry(al)) { Key k = ks.getKey(al, null);
        if (k instanceof PrivateKey) { keys++; out.append(pem("PRIVATE KEY", k.getEncoded()));
          for (Certificate c : ks.getCertificateChain(al)) { certs++; out.append(pem("CERTIFICATE", c.getEncoded())); } } }
      else if (ks.isCertificateEntry(al)) { certs++; out.append(pem("CERTIFICATE", ks.getCertificate(al).getEncoded())); }
    }
    System.out.println("llaves="+keys+" certificados="+certs);
    if (a.length > 1) { try (Writer w = new FileWriter(a[1])) { w.write(out.toString()); } System.out.println("escrito"); }
  }
}
