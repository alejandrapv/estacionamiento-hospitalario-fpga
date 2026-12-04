/*
  ============================================================================
  servidor_estacionamiento_esp32.ino
  Servidor del sistema de control de accesos y disponibilidad
  Estacionamiento hospitalario: FPGA DE10-Lite + ESP32 + app de MIT App Inventor

    App (celulares) <--WiFi, HTTP--> ESP32 <--UART 115200--> FPGA

  El ESP32:
    - Crea su propia red WiFi (o se conecta a una existente).
    - Recibe lo que manda la FPGA (E, A, T, X, P) y lleva el registro de
      cajones, avisos y alertas.
    - Guarda los vehículos registrados (placas, color, modelo) en su memoria
      flash, así no se borran si se reinicia.
    - Atiende a la app en:
        GET /api/app/estado?id=05&desde=12   -> todo lo que muestra la app
        GET /api/app/accion?accion=...       -> registrar, apartar, cancelar,
                                                llegue, atender, actualizar
    - Manda a la FPGA los comandos R, C, V, K, S.
  La FPGA sigue tomando las decisiones (estados, 30 s, alertas).

  Conexiones (GND común):
    FPGA GPIO[7] (TX, pin 8 del header)  ->  ESP32 GPIO16 (RX2)
    FPGA GPIO[6] (RX, pin 7 del header)  <-  ESP32 GPIO17 (TX2)
    FPGA GND (pin 12 o 30)               --  ESP32 GND

  Arduino IDE: placa "ESP32 Dev Module". No necesita librerías extra.

  LED azul del ESP32: encendido = la FPGA responde; parpadeando = sin datos de la FPGA.

  Monitor Serie (115200, "Nueva línea"):
    - Escribe R101, S, etc. para mandar comandos a la FPGA a mano.
    - Escribe BORRAR para borrar todos los vehículos registrados.
  ============================================================================
*/

#include <WiFi.h>
#include <WebServer.h>
#include <Preferences.h>

// ============================ CONFIGURA ESTO =================================
// true  = el ESP32 crea su propia red WiFi (recomendado: no depende del WiFi de la escuela)
// false = el ESP32 se conecta a una red WiFi existente (ver la IP en el Monitor Serie)
const bool  CREAR_RED_PROPIA  = true;
const char* RED_PROPIA_NOMBRE = "Estacionamiento-Hospital";
const char* RED_PROPIA_CLAVE  = "hospital123";            // mínimo 8 caracteres
const char* WIFI_SSID         = "NOMBRE_DE_TU_RED";        // solo si CREAR_RED_PROPIA = false
const char* WIFI_PASSWORD     = "CONTRASENA_DE_TU_RED";
// ============================================================================

// Deben coincidir con sistema_principal.v
const int NUM_CAJONES      = 4;
const int CAJON_AMBULANCIA = 4;     // C4 = exclusivo de ambulancias
const int SEG_RESERVA      = 30;
const int SEG_VERIFICACION = 10;

const int      PIN_RX_FPGA = 16;     // RX2 <- TX de la FPGA
const int      PIN_TX_FPGA = 17;     // TX2 -> RX de la FPGA
const uint32_t BAUD_FPGA   = 115200;
const int      PIN_LED     = 2;

HardwareSerial SerialFPGA(2);
WebServer      servidor(80);
Preferences    memoria;

// ============================================================================
// Estado del sistema
// ============================================================================
struct Cajon {
  char   estado;     // D, R, V, O, A
  String id;         // titular (00 = nadie, FF = ambulancia)
  int    restante;   // segundos de la reserva (-1 = no aplica)
};
Cajon cajones[NUM_CAJONES + 1];      // se usa del 1 al NUM_CAJONES

struct Usuario {
  bool   usado;
  String placas, color, modelo, nombre;
  bool   ambulancia;
};
Usuario usuarios[256];               // el índice es el ID (01 .. FE, FF = ambulancia)

const int MAX_EVENTOS = 20;
struct Evento {
  long          seq;
  unsigned long t;
  String        texto;
  String        nivel;   // libre, apartado, verificando, ocupado, alerta, rechazo, info
  int           cajon;
  String        id;      // a quién le interesa (para los avisos emergentes)
};
Evento eventos[MAX_EVENTOS];         // eventos[0] es el más reciente
int    numEventos = 0;
long   seqActual  = 0;

const int MAX_ALERTAS = 8;
struct Alerta {
  int           cajon;
  unsigned long t;
  String        descIntruso;
  String        descTitular;
  bool          atendida;
};
Alerta alertas[MAX_ALERTAS];         // alertas[0] es la más reciente
int    numAlertas = 0;

int    autosDentro = 0;
int    lugaresLibresFPGA = NUM_CAJONES;
unsigned long tUltimoFPGA  = 0;
unsigned long tUltimaSync  = 0;
unsigned long tUltimoWiFi  = 0;
String ultimoSolicitante[NUM_CAJONES + 1];
String ultimaAccion[NUM_CAJONES + 1];

String bufferFPGA, bufferMonitor;

// ============================================================================
// Ayudas
// ============================================================================
bool esHex2(const String& s) {
  return s.length() == 2 && isxdigit((unsigned char)s.charAt(0)) && isxdigit((unsigned char)s.charAt(1));
}

String idHex(int n) {
  char b[3];
  snprintf(b, sizeof(b), "%02X", n & 0xFF);
  return String(b);
}

int idNum(const String& id) {
  return (int)strtol(id.c_str(), nullptr, 16);
}

String hace(unsigned long t) {
  unsigned long s = (millis() - t) / 1000;
  if (s < 60)   return "hace " + String(s) + " s";
  if (s < 3600) return "hace " + String(s / 60) + " min";
  return "hace " + String(s / 3600) + " h";
}

bool fpgaActiva() {
  return tUltimoFPGA > 0 && (millis() - tUltimoFPGA) < 45000;
}

String vehiculo(const String& id) {
  if (id == "FF") return "una ambulancia";
  if (!esHex2(id) || !usuarios[idNum(id)].usado) return "el vehículo " + id;
  Usuario& u = usuarios[idNum(id)];
  String extra = u.color;
  if (u.modelo.length()) extra += (extra.length() ? " " : "") + u.modelo;
  if (extra.length()) return u.placas + " (" + extra + ")";
  return u.placas;
}

void agregarEvento(const String& texto, const char* nivel, int cajon, const String& id) {
  int hasta = numEventos < MAX_EVENTOS ? numEventos : MAX_EVENTOS - 1;
  for (int i = hasta; i > 0; i--) eventos[i] = eventos[i - 1];
  seqActual++;
  eventos[0].seq   = seqActual;
  eventos[0].t     = millis();
  eventos[0].texto = texto;
  eventos[0].nivel = nivel;
  eventos[0].cajon = cajon;
  eventos[0].id    = id;
  if (numEventos < MAX_EVENTOS) numEventos++;
  Serial.print(F("Aviso: "));
  Serial.println(texto);
}

void agregarAlerta(int cajon, const String& descIntruso, const String& descTitular) {
  int hasta = numAlertas < MAX_ALERTAS ? numAlertas : MAX_ALERTAS - 1;
  for (int i = hasta; i > 0; i--) alertas[i] = alertas[i - 1];
  alertas[0].cajon       = cajon;
  alertas[0].t           = millis();
  alertas[0].descIntruso = descIntruso;
  alertas[0].descTitular = descTitular;
  alertas[0].atendida    = false;
  if (numAlertas < MAX_ALERTAS) numAlertas++;
}

void enviarAFPGA(const String& comando) {
  SerialFPGA.print(comando);
  SerialFPGA.print('\n');
  Serial.print(F("-> FPGA: "));
  Serial.println(comando);
}

// ============================================================================
// Mensajes que llegan de la FPGA
// ============================================================================
void procesarLineaFPGA(String l) {
  l.trim();
  l.toUpperCase();
  if (l.length() == 0) return;
  Serial.print(F("<- FPGA: "));
  Serial.println(l);

  char tipo = l.charAt(0);

  if (tipo == 'E' && l.length() == 5) {
    // ---------------- Cambio de estado de un cajón: E k s hh ----------------
    int    k  = l.charAt(1) - '0';
    char   s  = l.charAt(2);
    String id = l.substring(3, 5);
    if (k < 1 || k > NUM_CAJONES || !esHex2(id) || strchr("DRVOA", s) == nullptr) return;
    tUltimoFPGA = millis();

    Cajon& c       = cajones[k];
    char   antes   = c.estado;
    String idAntes = c.id;
    c.estado = s;
    c.id     = id;
    if (s != 'R')         c.restante = -1;
    else if (antes == 'D') c.restante = SEG_RESERVA;

    if (antes == s) return;
    String L = "C" + String(k);
    switch (s) {
      case 'D':
        if (antes == 'R')
          agregarEvento("La reserva de " + L + " terminó: el lugar está disponible otra vez", "libre", k, idAntes);
        else
          agregarEvento("El lugar " + L + " se liberó", "libre", k, "");
        break;
      case 'R':
        if (antes == 'V')
          agregarEvento("El vehículo se retiró de " + L + " sin identificarse; la reserva sigue vigente", "apartado", k, id);
        else
          agregarEvento(L + " fue apartado por " + vehiculo(id) + ". Tiene " + String(SEG_RESERVA) + " s para llegar", "apartado", k, id);
        break;
      case 'V':
        agregarEvento("Llegó un vehículo a " + L + ". Debe identificarse en " + String(SEG_VERIFICACION) + " s", "verificando", k, id);
        break;
      case 'O':
        if (antes == 'A') {
          // el aviso de "alerta atendida" ya se generó al presionar el botón
        } else if (id == "FF") {
          agregarEvento("Ambulancia estacionada en " + L, "ocupado", k, "");
          if (antes == 'V' && idAntes != "FF" && idAntes != "00")
            agregarEvento("Una ambulancia usó " + L + " (prioridad). Tu reserva se canceló", "rechazo", k, idAntes);
        } else if (id == "00") {
          agregarEvento(L + " ocupado", "ocupado", k, "");
        } else {
          agregarEvento(vehiculo(id) + " llegó a su lugar " + L, "ocupado", k, id);
        }
        break;
      default:
        break;   // 'A': el aviso lo genera el mensaje A, que llega justo antes
    }

  } else if (tipo == 'A' && l.length() == 4) {
    // ---------------- Alerta de seguridad: A k hh ----------------
    int    k       = l.charAt(1) - '0';
    String intruso = l.substring(2, 4);
    if (k < 1 || k > NUM_CAJONES || !esHex2(intruso)) return;
    tUltimoFPGA = millis();

    bool   esAmb   = (k == CAJON_AMBULANCIA);
    String titular = esAmb ? String("FF") : cajones[k].id;
    String descIntruso = (intruso == "00") ? String("") : vehiculo(intruso);
    String descTitular = esAmb ? String("Cajón exclusivo de ambulancias")
                               : (titular != "00" ? vehiculo(titular) : String(""));
    agregarAlerta(k, descIntruso, descTitular);

    String quien = (intruso == "00") ? String("Vehículo no identificado") : String("El vehículo " + vehiculo(intruso));
    if (esAmb)
      agregarEvento("ALERTA en C" + String(k) + ": " + quien + " se estacionó en el cajón de ambulancias", "alerta", k, titular);
    else
      agregarEvento("ALERTA en C" + String(k) + ": " + quien + " ocupó un lugar apartado", "alerta", k, titular);

  } else if (tipo == 'T' && l.length() == 4) {
    // ---------------- Segundos restantes: T k dd ----------------
    int k = l.charAt(1) - '0';
    if (k < 1 || k > NUM_CAJONES) return;
    tUltimoFPGA = millis();
    cajones[k].restante = l.substring(2).toInt();

  } else if (tipo == 'X' && l.length() == 3) {
    // ---------------- Solicitud rechazada: X k m ----------------
    int k = l.charAt(1) - '0';
    if (k < 1 || k > NUM_CAJONES) return;
    tUltimoFPGA = millis();
    String motivo;
    switch (l.charAt(2)) {
      case 'O': motivo = "el lugar ya no está disponible"; break;
      case 'U': motivo = "ya tienes otro lugar apartado"; break;
      case 'B': motivo = "ese cajón es exclusivo para ambulancias"; break;
      case 'C': motivo = "solo quien lo apartó puede cancelar, y solo mientras siga apartado"; break;
      default:  motivo = "datos inválidos"; break;
    }
    String accion = (ultimaAccion[k] == "cancelar") ? String("cancelar la reserva de") : String("apartar");
    agregarEvento("No se pudo " + accion + " C" + String(k) + ": " + motivo, "rechazo", k, ultimoSolicitante[k]);

  } else if (tipo == 'P' && l.length() == 3) {
    // ---------------- Contador de entrada/salida: P o d ----------------
    tUltimoFPGA = millis();
    autosDentro       = l.charAt(1) - '0';
    lugaresLibresFPGA = l.charAt(2) - '0';

  } else {
    Serial.print(F("Mensaje no reconocido: "));
    Serial.println(l);
  }
}

// ============================================================================
// Vehículos registrados (se guardan en la memoria flash)
// ============================================================================
void guardarUsuario(int n) {
  Usuario& u = usuarios[n];
  String clave = "u" + idHex(n);
  String dato  = u.placas + "|" + u.color + "|" + u.modelo + "|" + u.nombre + "|" + (u.ambulancia ? "1" : "0");
  memoria.putString(clave.c_str(), dato);
}

void cargarUsuarios() {
  int cuantos = 0;
  for (int n = 1; n <= 255; n++) {
    String clave = "u" + idHex(n);
    String dato  = memoria.getString(clave.c_str(), "");
    if (dato.length() == 0) continue;
    String partes[5];
    int inicio = 0;
    for (int i = 0; i < 5; i++) {
      int fin = dato.indexOf('|', inicio);
      if (fin < 0) fin = dato.length();
      partes[i] = dato.substring(inicio, fin);
      inicio = fin + 1;
    }
    Usuario& u = usuarios[n];
    u.usado = true;
    u.placas = partes[0]; u.color = partes[1]; u.modelo = partes[2]; u.nombre = partes[3];
    u.ambulancia = (partes[4] == "1");
    cuantos++;
  }
  Serial.print(F("Vehículos registrados guardados: "));
  Serial.println(cuantos);
}

void borrarUsuarios() {
  memoria.clear();
  for (int n = 0; n < 256; n++) usuarios[n].usado = false;
  Serial.println(F("Se borraron todos los vehículos registrados."));
}

String limpiar(String t, unsigned int max) {
  String r;
  for (unsigned int i = 0; i < t.length(); i++) {
    char c = t.charAt(i);
    if (c == '<' || c == '>' || c == '"' || c == '\'' || c == '`' || c == '|' || c == '\\') continue;
    if ((uint8_t)c < 0x20) continue;
    r += c;
  }
  r.trim();
  if (r.length() > max) r = r.substring(0, max);
  return r;
}

String normalizarPlacas(String t) {
  t.trim();
  t.toUpperCase();
  String r;
  bool espacio = false;
  for (unsigned int i = 0; i < t.length(); i++) {
    char c = t.charAt(i);
    if (c == ' ') { espacio = true; continue; }
    if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-') {
      if (espacio && r.length()) r += '-';
      espacio = false;
      r += c;
    }
  }
  if (r.length() > 10) r = r.substring(0, 10);
  return r;
}

String textoUsuario(int n) {
  Usuario& u = usuarios[n];
  String extra = u.color;
  if (u.modelo.length()) extra += (extra.length() ? " " : "") + u.modelo;
  return u.placas + "  ·  " + extra + (u.ambulancia ? "  ·  AMBULANCIA" : "") + "  (ID " + idHex(n) + ")";
}

// ============================================================================
// JSON
// ============================================================================
String js(const String& s) {
  String r = "\"";
  for (unsigned int i = 0; i < s.length(); i++) {
    char c = s.charAt(i);
    if (c == '"')       r += "\\\"";
    else if (c == '\\') r += "\\\\";
    else if (c == '\n') r += "\\n";
    else if ((uint8_t)c < 0x20) r += ' ';
    else r += c;
  }
  r += "\"";
  return r;
}

String jb(bool b) { return b ? String("true") : String("false"); }

void campo(String& j, const char* clave, const String& valorJson) {
  if (j.length() > 1) j += ",";
  j += "\"";
  j += clave;
  j += "\":";
  j += valorJson;
}

// Color en el formato de App Inventor (entero con signo de 0xAARRGGBB)
String colorApp(uint32_t rgb) {
  int32_t v = (int32_t)(0xFF000000UL | rgb);
  return String((long)v);
}

void responderJSON(int codigo, const String& json) {
  servidor.send(codigo, "application/json; charset=utf-8", json);
}

// ============================================================================
// GET /api/app/estado?id=05&desde=12
// ============================================================================
void manejarEstado() {
  String idPedido = servidor.arg("id");
  idPedido.toUpperCase();
  String yo = (esHex2(idPedido) && idPedido != "00") ? idPedido : String("");
  bool   soyAmbulancia = (yo == "FF") || (yo.length() && usuarios[idNum(yo)].usado && usuarios[idNum(yo)].ambulancia);
  long   desde = servidor.arg("desde").length() ? servidor.arg("desde").toInt() : -1;

  int miReserva = 0;
  for (int k = 1; k <= NUM_CAJONES; k++)
    if (yo.length() && (cajones[k].estado == 'R' || cajones[k].estado == 'V') && cajones[k].id == yo) miReserva = k;

  String j = "{";
  j.reserve(2500);
  campo(j, "conexion", js(String("ESP32 ✓     FPGA ") + (fpgaActiva() ? "✓" : "✗ (sin datos)")));

  // ---------------- Cajones ----------------
  int libres = 0, apartados = 0;
  for (int k = 1; k <= NUM_CAJONES; k++) {
    Cajon& c = cajones[k];
    bool esAmb = (k == CAJON_AMBULANCIA);
    bool esMio = yo.length() && c.id == yo;
    String titulo, detalle, boton, accion;
    uint32_t color = 0xBBF7D0;

    switch (c.estado) {
      case 'D':
        color  = esAmb ? 0xBFDBFE : 0xBBF7D0;
        titulo = esAmb ? "LIBRE · SOLO AMBULANCIAS" : "DISPONIBLE";
        if (!esAmb) libres++;
        if (esAmb)                detalle = "Exclusivo para ambulancias";
        else if (!yo.length())    detalle = "Registra tu vehículo para apartarlo";
        else if (soyAmbulancia)   detalle = "Las ambulancias no necesitan apartar";
        else if (miReserva)       detalle = "Ya tienes apartado C" + String(miReserva);
        else { detalle = "Apártalo por " + String(SEG_RESERVA) + " segundos"; boton = "Apartar"; accion = "apartar"; }
        break;
      case 'R':
        color = 0xFDE68A;
        apartados++;
        titulo  = esMio ? "APARTADO PARA TI" : "APARTADO";
        detalle = "Quedan " + String(c.restante < 0 ? SEG_RESERVA : c.restante) + " s";
        if (esMio) { boton = "Cancelar"; accion = "cancelar"; }
        break;
      case 'V':
        color = 0xFCD34D;
        apartados++;
        titulo  = "VERIFICANDO";
        detalle = esMio ? "Llegó un vehículo a tu lugar. ¿Eres tú?" : "Llegó un vehículo, esperando identificación";
        if (yo.length()) { boton = "Ya llegué"; accion = "llegue"; }
        break;
      case 'O':
        color   = 0xFECACA;
        titulo  = "OCUPADO";
        detalle = (c.id == "FF") ? "Ambulancia" : (esMio ? "Ocupado por ti" : "Ocupado");
        break;
      case 'A':
        color   = 0xF87171;
        titulo  = "¡ALERTA!";
        detalle = "Vehículo no autorizado. Seguridad notificada";
        break;
    }
    String p = "c" + String(k) + "_";
    campo(j, (p + "texto").c_str(),   js("C" + String(k) + "  ·  " + titulo + "\n" + detalle));
    campo(j, (p + "color").c_str(),   colorApp(color));
    campo(j, (p + "boton").c_str(),   js(boton));
    campo(j, (p + "accion").c_str(),  js(accion));
    campo(j, (p + "visible").c_str(), jb(boton.length() > 0));
  }
  campo(j, "resumen", js("Libres: " + String(libres) + "     Apartados: " + String(apartados) +
                         "     Autos dentro: " + String(autosDentro)));

  // ---------------- Avisos ----------------
  String avisos;
  for (int i = 0; i < numEventos && i < 6; i++) {
    if (avisos.length()) avisos += "\n";
    avisos += "• " + eventos[i].texto + "  (" + hace(eventos[i].t) + ")";
  }
  campo(j, "avisos", js(avisos.length() ? avisos : String("Sin avisos todavía")));

  // ---------------- Alertas pendientes ----------------
  String textoAlertas;
  int primerCajon = 0;
  for (int i = 0; i < numAlertas; i++) {
    Alerta& a = alertas[i];
    if (a.atendida) continue;
    if (!primerCajon) primerCajon = a.cajon;
    if (textoAlertas.length()) textoAlertas += "\n\n";
    textoAlertas += "⚠ C" + String(a.cajon) + "  (" + hace(a.t) + ")\nInfractor: " +
                    (a.descIntruso.length() ? a.descIntruso : String("no identificado")) +
                    "\nLugar de: " + (a.descTitular.length() ? a.descTitular : String("sin titular"));
  }
  campo(j, "alerta_pendiente", jb(primerCajon > 0));
  campo(j, "alerta_cajon", js(primerCajon ? String(primerCajon) : String("")));
  campo(j, "alerta_boton", js(primerCajon ? String("Atender alerta de C" + String(primerCajon) + " y aplicar sanción") : String("")));
  campo(j, "alerta_texto", js(textoAlertas.length() ? textoAlertas : String("Sin alertas pendientes")));

  // ---------------- Avisos nuevos para este celular ----------------
  String toast;
  bool vibrar = false;
  if (desde >= 0 && desde <= seqActual) {
    for (int i = numEventos - 1; i >= 0; i--) {        // del más viejo al más nuevo
      Evento& e = eventos[i];
      if (e.seq <= desde) continue;
      bool   mio = yo.length() && e.id == yo;
      String t;
      if (e.nivel == "alerta")                      { t = e.texto; vibrar = true; }
      else if (mio && e.nivel == "verificando")     { t = "¡Llegó un vehículo a tu lugar C" + String(e.cajon) + "! Si eres tú, presiona \"Ya llegué\""; vibrar = true; }
      else if (mio && e.nivel == "libre")           { t = "Tu reserva de C" + String(e.cajon) + " terminó"; }
      else if (mio && (e.nivel == "rechazo" || e.nivel == "apartado" || e.nivel == "ocupado")) { t = e.texto; }
      else if (e.nivel == "libre")                  { t = e.texto; }
      if (t.length()) {
        if (toast.length()) toast += "\n";
        toast += t;
      }
    }
  }
  campo(j, "toast", js(toast));
  campo(j, "vibrar", jb(vibrar));
  campo(j, "seq", String(seqActual));
  campo(j, "mi_texto", js((yo.length() && usuarios[idNum(yo)].usado) ? textoUsuario(idNum(yo)) : String("")));
  j += "}";
  responderJSON(200, j);
}

// ============================================================================
// GET /api/app/accion?accion=...&cajon=...&id=...
// ============================================================================
void responderAccion(bool ok, const String& mensaje) {
  responderJSON(200, "{\"ok\":" + jb(ok) + ",\"mensaje\":" + js(mensaje) + "}");
}

void manejarAccion() {
  String accion = servidor.arg("accion");
  String k      = servidor.arg("cajon");
  String id     = servidor.arg("id");
  id.toUpperCase();
  int  nk          = k.toInt();
  bool cajonValido = (k.length() == 1 && nk >= 1 && nk <= NUM_CAJONES);
  bool idValido    = esHex2(id) && id != "00";

  // ---------------- Registro ----------------
  if (accion == "registrar") {
    String placas = normalizarPlacas(servidor.arg("placas"));
    if (placas.length() < 3) { responderAccion(false, "Escribe unas placas válidas (mínimo 3 caracteres)."); return; }
    String amb = servidor.arg("ambulancia");
    amb.toLowerCase();
    bool esAmbulancia = (amb == "true");

    int nuevo = 0;
    if (esAmbulancia) {
      nuevo = 0xFF;
    } else {
      for (int n = 1; n < 255; n++) if (usuarios[n].usado && usuarios[n].placas == placas) nuevo = n;
      for (int n = 1; n < 255 && !nuevo; n++) if (!usuarios[n].usado) nuevo = n;
    }
    if (!nuevo) { responderAccion(false, "Ya no hay IDs disponibles."); return; }

    Usuario& u = usuarios[nuevo];
    bool previo = u.usado;
    String color = limpiar(servidor.arg("color"), 20);
    String modelo = limpiar(servidor.arg("modelo"), 30);
    String nombre = limpiar(servidor.arg("nombre"), 40);
    if (!previo) { u.color = ""; u.modelo = ""; u.nombre = ""; }
    u.usado = true;
    u.placas = placas;
    if (color.length())  u.color  = color;     // si viene vacío se conserva el anterior
    if (modelo.length()) u.modelo = modelo;
    if (nombre.length()) u.nombre = nombre;
    u.ambulancia = esAmbulancia;
    guardarUsuario(nuevo);
    if (!previo) agregarEvento("Vehículo registrado: " + vehiculo(idHex(nuevo)) + " (ID " + idHex(nuevo) + ")", "info", 0, idHex(nuevo));

    responderJSON(200, "{\"ok\":true,\"id\":" + js(idHex(nuevo)) + ",\"texto\":" + js(textoUsuario(nuevo)) +
                       ",\"mensaje\":" + js("Vehículo registrado. Tu ID es " + idHex(nuevo)) + "}");
    return;
  }

  // ---------------- Comandos para la FPGA ----------------
  String comando, mensaje;
  if (accion == "apartar" || accion == "cancelar") {
    if (!cajonValido || !idValido) { responderAccion(false, "Solicitud inválida."); return; }
    comando = String(accion == "apartar" ? "R" : "C") + k + id;
    ultimoSolicitante[nk] = id;
    ultimaAccion[nk] = accion;
    mensaje = (accion == "apartar") ? "Solicitud enviada, espera la confirmación." : "Cancelación enviada.";
  } else if (accion == "llegue") {
    if (!cajonValido || !idValido) { responderAccion(false, "Solicitud inválida."); return; }
    comando = "V" + k + id;
    mensaje = "Identificación enviada.";
  } else if (accion == "atender") {
    if (!cajonValido) { responderAccion(false, "Solicitud inválida."); return; }
    comando = "K" + k;
    for (int i = 0; i < numAlertas; i++) if (alertas[i].cajon == nk) alertas[i].atendida = true;
    agregarEvento("Seguridad atendió la alerta de C" + k + " (sanción aplicada)", "info", nk, "");
    mensaje = "Alerta marcada como atendida.";
  } else if (accion == "actualizar") {
    comando = "S";
    mensaje = "Sincronizando con la FPGA...";
  } else {
    responderAccion(false, "Acción desconocida.");
    return;
  }

  enviarAFPGA(comando);
  if (!fpgaActiva()) mensaje += " (Aviso: la FPGA no ha respondido últimamente)";
  responderAccion(true, mensaje);
}

void manejarRaiz() {
  servidor.send(200, "text/plain; charset=utf-8",
                "Servidor del estacionamiento funcionando.\n"
                "Usa la app de MIT App Inventor.\n"
                "Prueba: /api/app/estado");
}

void manejarNoEncontrado() {
  servidor.send(404, "text/plain; charset=utf-8", "No encontrado");
}

// ============================================================================
// UART y Monitor Serie
// ============================================================================
void leerFPGA() {
  while (SerialFPGA.available()) {
    char c = (char)SerialFPGA.read();
    if (c == '\n') {
      if (bufferFPGA.length()) procesarLineaFPGA(bufferFPGA);
      bufferFPGA = "";
    } else if (c != '\r' && (uint8_t)c >= 32 && (uint8_t)c < 127 && bufferFPGA.length() < 40) {
      bufferFPGA += c;
    }
  }
}

void leerMonitorSerie() {
  while (Serial.available()) {
    char c = (char)Serial.read();
    if (c == '\n') {
      bufferMonitor.trim();
      bufferMonitor.toUpperCase();
      if (bufferMonitor == "BORRAR") borrarUsuarios();
      else if (bufferMonitor.length()) enviarAFPGA(bufferMonitor);
      bufferMonitor = "";
    } else if (c != '\r' && bufferMonitor.length() < 40) {
      bufferMonitor += c;
    }
  }
}

// ============================================================================
void iniciarWiFi() {
  if (CREAR_RED_PROPIA) {
    WiFi.mode(WIFI_AP);
    WiFi.softAP(RED_PROPIA_NOMBRE, RED_PROPIA_CLAVE, 1, 0, 8);   // hasta 8 celulares
    delay(200);
    Serial.print(F("Red WiFi creada: "));
    Serial.print(RED_PROPIA_NOMBRE);
    Serial.print(F("  (clave: "));
    Serial.print(RED_PROPIA_CLAVE);
    Serial.println(F(")"));
    Serial.print(F("IP para la app: "));
    Serial.println(WiFi.softAPIP());
  } else {
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
    Serial.print(F("Conectando a WiFi"));
    unsigned long inicio = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - inicio < 20000) {
      delay(300);
      Serial.print('.');
    }
    Serial.println();
    if (WiFi.status() == WL_CONNECTED) {
      Serial.print(F("IP para la app: "));
      Serial.println(WiFi.localIP());
    } else {
      Serial.println(F("No se pudo conectar al WiFi; se seguirá intentando."));
    }
    tUltimoWiFi = millis();
  }
}

void setup() {
  Serial.begin(115200);
  delay(300);
  SerialFPGA.begin(BAUD_FPGA, SERIAL_8N1, PIN_RX_FPGA, PIN_TX_FPGA);
  pinMode(PIN_LED, OUTPUT);
  Serial.println();
  Serial.println(F("=== Servidor del estacionamiento (ESP32) ==="));

  for (int k = 1; k <= NUM_CAJONES; k++) {
    cajones[k].estado   = 'D';
    cajones[k].id       = (k == CAJON_AMBULANCIA) ? "FF" : "00";
    cajones[k].restante = -1;
  }
  for (int n = 0; n < 256; n++) usuarios[n].usado = false;

  memoria.begin("estacion", false);
  cargarUsuarios();

  iniciarWiFi();

  servidor.on("/api/app/estado", HTTP_GET, manejarEstado);
  servidor.on("/api/app/accion", HTTP_GET, manejarAccion);
  servidor.on("/", HTTP_GET, manejarRaiz);
  servidor.onNotFound(manejarNoEncontrado);
  servidor.begin();
  Serial.println(F("Servidor HTTP listo en el puerto 80."));

  delay(300);
  enviarAFPGA("S");          // pedir a la FPGA el estado de todos los cajones
  tUltimaSync = millis();
}

void loop() {
  servidor.handleClient();
  leerFPGA();
  leerMonitorSerie();

  // Cada 30 s se le pide a la FPGA su estado (sirve para saber si responde)
  if (millis() - tUltimaSync > 30000) {
    tUltimaSync = millis();
    enviarAFPGA("S");
  }

  // Reconexión si se usa una red existente
  if (!CREAR_RED_PROPIA && WiFi.status() != WL_CONNECTED && millis() - tUltimoWiFi > 10000) {
    tUltimoWiFi = millis();
    WiFi.disconnect();
    WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  }

  // LED: fijo = la FPGA responde, parpadeando = sin datos de la FPGA
  digitalWrite(PIN_LED, fpgaActiva() ? HIGH : ((millis() / 400) % 2));
}
