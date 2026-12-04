// ============================================================================
// sistema_principal.v   (TOP LEVEL)
// Sistema de control de accesos y disponibilidad - Estacionamiento hospitalario
// FPGA: Terasic DE10-Lite (MAX 10, reloj de 50 MHz)
//
// Los nombres de los puertos son los mismos del proyecto "Golden Top" de
// Terasic (MAX10_CLK1_50, KEY, SW, LEDR, HEX0..HEX5, GPIO), así que puedes
// reutilizar el archivo .qsf de asignación de pines de tu práctica de UART.
//
// ------------------------------- CAJONES ------------------------------------
//   C1, C2, C3 : cajones normales (se pueden apartar desde la app)
//   C4         : cajón EXCLUSIVO de ambulancias (LED azul cuando está libre)
//
// ---------------------------- CONEXIONES GPIO -------------------------------
//   (Pin del header JP1 de 40 pines entre paréntesis; verifícalo con la
//    figura del manual de la DE10-Lite)
//   GPIO[0]  (1)  sensor IR cajón C1       entrada, activo en bajo
//   GPIO[1]  (2)  sensor IR cajón C2       entrada, activo en bajo
//   GPIO[2]  (3)  sensor IR cajón C3       entrada, activo en bajo
//   GPIO[3]  (4)  sensor IR cajón C4 (amb) entrada, activo en bajo
//   GPIO[4]  (5)  sensor IR de ENTRADA     entrada, activo en bajo
//   GPIO[5]  (6)  sensor IR de SALIDA      entrada, activo en bajo
//   GPIO[6]  (7)  UART RX  <- TX del ESP32
//   GPIO[7]  (8)  UART TX  -> RX del ESP32
//   GPIO[8]  (9)  salida de buzzer (opcional; no se conectó: la alerta se envía a la app)
//   GPIO[10..12] (13,14,15) LED RGB C1  (R, G, B)
//   GPIO[13..15] (16,17,18) LED RGB C2  (R, G, B)
//   GPIO[16..18] (19,20,21) LED RGB C3  (R, G, B)
//   GPIO[19..21] (22,23,24) LED RGB C4  (R, G, B)
//   Pin 12 / 30 = GND, pin 29 = 3.3 V, pin 11 = 5 V
//
// ------------------------------ EN LA TARJETA -------------------------------
//   KEY0        : reset
//   KEY1        : ejecutar comando local (para probar SIN la app)
//   SW[1:0]     : cajón seleccionado (00 = C1 ... 11 = C4)
//   SW[7:2]     : ID de usuario para el comando local (111111 = ambulancia FF)
//   SW[9:8]     : comando local: 00 apartar, 01 identificar ("ya llegué"),
//                                10 cancelar, 11 atender alerta
//   HEX5        : lugares disponibles (contador de entrada/salida)
//   HEX4        : autos dentro
//   HEX3        : número del cajón seleccionado
//   HEX2        : estado del cajón seleccionado: d=disponible, r=apartado,
//                 U=verificando, o=ocupado, A=alerta
//   HEX1..HEX0  : segundos restantes de la reserva del cajón seleccionado
//   LEDR[3:0]   : lectura de los sensores de cajón (para calibrarlos)
//   LEDR[7:4]   : alerta en C1..C4
//   LEDR[8]     : el último comando fue rechazado
//   LEDR[9]     : estacionamiento lleno
// ============================================================================
module sistema_principal #(
    parameter CLK_HZ           = 50_000_000,
    parameter BAUD             = 115_200,
    parameter CICLOS_8HZ       = CLK_HZ / 8,     // base de tiempo de 1/8 s
    parameter CICLOS_FILTRO    = CLK_HZ / 20,    // filtro de sensores: 50 ms
    parameter SEG_RESERVA      = 30,             // duración de la reserva
    parameter SEG_VERIFICACION = 10,             // tiempo para identificarse
    parameter ANODO_COMUN      = 1               // 1 = LED RGB de ánodo común (un 0 enciende)
)(
    input  wire        MAX10_CLK1_50,
    input  wire [1:0]  KEY,
    input  wire [9:0]  SW,
    output wire [9:0]  LEDR,
    output wire [7:0]  HEX0,
    output wire [7:0]  HEX1,
    output wire [7:0]  HEX2,
    output wire [7:0]  HEX3,
    output wire [7:0]  HEX4,
    output wire [7:0]  HEX5,
    inout  wire [35:0] GPIO
);

    // ------------------------------------------------------------------------
    // Configuración
    // ------------------------------------------------------------------------
    localparam         N                  = 4;        // número de cajones
    localparam [N-1:0] MASCARA_AMBULANCIA = 4'b1000;  // C4 = exclusivo ambulancia
    localparam [7:0]   ID_AMBULANCIA      = 8'hFF;

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

    localparam CMD_RESERVAR  = 3'd0;
    localparam CMD_CANCELAR  = 3'd1;
    localparam CMD_VERIFICAR = 3'd2;
    localparam CMD_ATENDER   = 3'd3;
    localparam CMD_ESTADO    = 3'd4;

    genvar i;

    // ------------------------------------------------------------------------
    // Reloj y reset (KEY0 es activo en bajo)
    // ------------------------------------------------------------------------
    wire clk = MAX10_CLK1_50;

    reg [1:0] rst_sinc = 2'b11;
    always @(posedge clk)
        rst_sinc <= {rst_sinc[0], ~KEY[0]};
    wire reset = rst_sinc[1];

    // ------------------------------------------------------------------------
    // Pines GPIO
    // ------------------------------------------------------------------------
    wire [N-1:0]   sensor_crudo     = GPIO[3:0];
    wire           entrada_cruda    = GPIO[4];
    wire           salida_cruda     = GPIO[5];
    wire           uart_rx_pin      = GPIO[6];
    wire           uart_tx_pin;
    wire           buzzer;
    wire [3*N-1:0] rgb;               // {.., B1, G1, R1} -> R=3i, G=3i+1, B=3i+2

    assign GPIO[6:0]   = 7'bzzzzzzz;  // entradas: alta impedancia
    assign GPIO[7]     = uart_tx_pin;
    assign GPIO[8]     = buzzer;
    assign GPIO[9]     = 1'bz;
    assign GPIO[21:10] = rgb;
    assign GPIO[35:22] = {14{1'bz}};

    // ------------------------------------------------------------------------
    // Base de tiempo: tick de 8 Hz -> tick de 1 s y señales de parpadeo
    // ------------------------------------------------------------------------
    reg [31:0] div_8hz;
    reg        tick_8hz;
    reg [2:0]  fase;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            div_8hz  <= 32'd0;
            tick_8hz <= 1'b0;
            fase     <= 3'd0;
        end
        else begin
            tick_8hz <= 1'b0;
            if (div_8hz >= CICLOS_8HZ - 1) begin
                div_8hz  <= 32'd0;
                tick_8hz <= 1'b1;
            end
            else
                div_8hz <= div_8hz + 1'b1;

            if (tick_8hz)
                fase <= fase + 1'b1;
        end
    end

    wire tick_1s         = tick_8hz && (fase == 3'd7);
    wire parpadeo_rapido = fase[0];   // 4 Hz
    wire parpadeo_lento  = fase[2];   // 1 Hz

    // ------------------------------------------------------------------------
    // Sensores (filtrados)
    // ------------------------------------------------------------------------
    wire [N-1:0] presente;

    generate
        for (i = 0; i < N; i = i + 1) begin : g_sensores
            sensor_cajon #(
                .ACTIVO_BAJO   (1),
                .CICLOS_FILTRO (CICLOS_FILTRO)
            ) u_sensor (
                .clk         (clk),
                .reset       (reset),
                .senal_cruda (sensor_crudo[i]),
                .presente    (presente[i]),
                .llego       (),
                .salio       ()
            );
        end
    endgenerate

    wire pulso_entrada, pulso_salida, pulso_key1;

    sensor_cajon #(.ACTIVO_BAJO(1), .CICLOS_FILTRO(CICLOS_FILTRO)) u_sensor_entrada (
        .clk(clk), .reset(reset), .senal_cruda(entrada_cruda),
        .presente(), .llego(pulso_entrada), .salio()
    );

    sensor_cajon #(.ACTIVO_BAJO(1), .CICLOS_FILTRO(CICLOS_FILTRO)) u_sensor_salida (
        .clk(clk), .reset(reset), .senal_cruda(salida_cruda),
        .presente(), .llego(pulso_salida), .salio()
    );

    // KEY1 usa el mismo filtro (quita rebotes del botón)
    sensor_cajon #(.ACTIVO_BAJO(1), .CICLOS_FILTRO(CICLOS_FILTRO)) u_key1 (
        .clk(clk), .reset(reset), .senal_cruda(KEY[1]),
        .presente(), .llego(pulso_key1), .salio()
    );

    // ------------------------------------------------------------------------
    // Contador de autos en la entrada/salida (tu módulo)
    // ------------------------------------------------------------------------
    wire [3:0] autos_dentro;
    wire [3:0] lugares_libres;
    wire       lleno;

    contador_bidireccional #(.CAPACIDAD(N)) u_contador (
        .clk         (clk),
        .reset       (reset),
        .entrada     (pulso_entrada),
        .salida      (pulso_salida),
        .ocupados    (autos_dentro),
        .disponibles (lugares_libres),
        .lleno       (lleno)
    );

    // ------------------------------------------------------------------------
    // UART + decodificador de comandos de la app
    // ------------------------------------------------------------------------
    wire [7:0] rx_dato;
    wire       rx_valido;
    wire [7:0] tx_dato;
    wire       tx_iniciar;
    wire       tx_ocupado;

    uart_rx_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_uart (
        .clk        (clk),
        .reset      (reset),
        .rx         (uart_rx_pin),
        .rx_dato    (rx_dato),
        .rx_valido  (rx_valido),
        .tx_dato    (tx_dato),
        .tx_iniciar (tx_iniciar),
        .tx         (uart_tx_pin),
        .tx_ocupado (tx_ocupado)
    );

    wire       uart_cmd_valido;
    wire [2:0] uart_cmd_tipo;
    wire [2:0] uart_cmd_cajon;
    wire [7:0] uart_cmd_id;

    decodificador_comandos u_decodificador (
        .clk        (clk),
        .reset      (reset),
        .rx_dato    (rx_dato),
        .rx_valido  (rx_valido),
        .cmd_valido (uart_cmd_valido),
        .cmd_tipo   (uart_cmd_tipo),
        .cmd_cajon  (uart_cmd_cajon),
        .cmd_id     (uart_cmd_id)
    );

    // ------------------------------------------------------------------------
    // Comando local con switches + KEY1 (para probar sin la app)
    // ------------------------------------------------------------------------
    wire [2:0] tipo_local  = (SW[9:8] == 2'b00) ? CMD_RESERVAR  :
                             (SW[9:8] == 2'b01) ? CMD_VERIFICAR :
                             (SW[9:8] == 2'b10) ? CMD_CANCELAR  : CMD_ATENDER;
    wire [2:0] cajon_local = {1'b0, SW[1:0]};
    wire [7:0] id_local    = (SW[7:2] == 6'h3F) ? ID_AMBULANCIA : {2'b00, SW[7:2]};

    // Registro de comando: junta las dos fuentes y deja los datos estables
    reg       cmd_valido;
    reg [2:0] cmd_tipo;
    reg [2:0] cmd_cajon;
    reg [7:0] cmd_id;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            cmd_valido <= 1'b0;
            cmd_tipo   <= 3'd0;
            cmd_cajon  <= 3'd0;
            cmd_id     <= 8'h00;
        end
        else begin
            cmd_valido <= uart_cmd_valido | pulso_key1;
            if (uart_cmd_valido) begin
                cmd_tipo  <= uart_cmd_tipo;
                cmd_cajon <= uart_cmd_cajon;
                cmd_id    <= uart_cmd_id;
            end
            else if (pulso_key1) begin
                cmd_tipo  <= tipo_local;
                cmd_cajon <= cajon_local;
                cmd_id    <= id_local;
            end
        end
    end

    wire sol_reserva   = cmd_valido && ((cmd_tipo == CMD_RESERVAR) || (cmd_tipo == CMD_CANCELAR));
    wire sol_verificar = cmd_valido &&  (cmd_tipo == CMD_VERIFICAR);
    wire sol_estado    = cmd_valido &&  (cmd_tipo == CMD_ESTADO);

    // ------------------------------------------------------------------------
    // Buses con la información de todos los cajones
    // ------------------------------------------------------------------------
    wire [3*N-1:0] estados;
    wire [8*N-1:0] ids_reserva;
    wire [8*N-1:0] ids_intruso;
    wire [6*N-1:0] restantes;
    wire [N-1:0]   tiempo_agotado;
    wire [N-1:0]   alertas;

    // ------------------------------------------------------------------------
    // Control de reservas
    // ------------------------------------------------------------------------
    wire [N-1:0] reservar, cancelar;
    wire [7:0]   id_aprobado;
    wire         rechazo;
    wire [2:0]   rechazo_cajon;
    wire [7:0]   rechazo_motivo;

    control_reservas #(
        .N                  (N),
        .MASCARA_AMBULANCIA (MASCARA_AMBULANCIA),
        .ID_AMBULANCIA      (ID_AMBULANCIA)
    ) u_reservas (
        .clk            (clk),
        .reset          (reset),
        .solicitud      (sol_reserva),
        .es_cancelacion (cmd_tipo == CMD_CANCELAR),
        .cajon          (cmd_cajon),
        .id_usuario     (cmd_id),
        .estados        (estados),
        .ids_reserva    (ids_reserva),
        .reservar       (reservar),
        .cancelar       (cancelar),
        .id_aprobado    (id_aprobado),
        .rechazo        (rechazo),
        .rechazo_cajon  (rechazo_cajon),
        .rechazo_motivo (rechazo_motivo)
    );

    // ------------------------------------------------------------------------
    // Verificador de acceso
    // ------------------------------------------------------------------------
    wire [N-1:0] acceso_ok, acceso_mal;
    wire [7:0]   id_verificado;

    verificador_acceso #(
        .N             (N),
        .ID_AMBULANCIA (ID_AMBULANCIA)
    ) u_verificador (
        .clk           (clk),
        .reset         (reset),
        .verificar     (sol_verificar),
        .cajon         (cmd_cajon),
        .id_detectado  (cmd_id),
        .ids_reserva   (ids_reserva),
        .acceso_ok     (acceso_ok),
        .acceso_mal    (acceso_mal),
        .id_verificado (id_verificado)
    );

    // ------------------------------------------------------------------------
    // Un estado_cajon + temporizador_30s + control_led_rgb por cajón
    // ------------------------------------------------------------------------
    generate
        for (i = 0; i < N; i = i + 1) begin : g_cajon

            estado_cajon #(
                .EXCLUSIVO_AMBULANCIA (MASCARA_AMBULANCIA[i]),
                .ID_AMBULANCIA        (ID_AMBULANCIA),
                .SEG_VERIFICACION     (SEG_VERIFICACION)
            ) u_estado (
                .clk            (clk),
                .reset          (reset),
                .tick_1s        (tick_1s),
                .presente       (presente[i]),
                .reservar       (reservar[i]),
                .id_nuevo       (id_aprobado),
                .cancelar       (cancelar[i]),
                .tiempo_agotado (tiempo_agotado[i]),
                .acceso_ok      (acceso_ok[i]),
                .acceso_mal     (acceso_mal[i]),
                .id_detectado   (id_verificado),
                .atender        (cmd_valido && (cmd_tipo == CMD_ATENDER) && (cmd_cajon == i)),
                .estado         (estados[3*i +: 3]),
                .id_reserva     (ids_reserva[8*i +: 8]),
                .id_intruso     (ids_intruso[8*i +: 8])
            );

            temporizador_30s #(
                .SEGUNDOS (SEG_RESERVA)
            ) u_temporizador (
                .clk      (clk),
                .reset    (reset),
                .tick_1s  (tick_1s),
                .cargar   (reservar[i]),
                .contar   (estados[3*i +: 3] == RESERVADO),
                .restante (restantes[6*i +: 6]),
                .agotado  (tiempo_agotado[i])
            );

            control_led_rgb #(
                .ANODO_COMUN          (ANODO_COMUN),
                .EXCLUSIVO_AMBULANCIA (MASCARA_AMBULANCIA[i])
            ) u_led (
                .estado          (estados[3*i +: 3]),
                .parpadeo_lento  (parpadeo_lento),
                .parpadeo_rapido (parpadeo_rapido),
                .r               (rgb[3*i]),
                .g               (rgb[3*i + 1]),
                .b               (rgb[3*i + 2])
            );

            assign alertas[i] = (estados[3*i +: 3] == ALERTA);
        end
    endgenerate

    // Buzzer: suena intermitente (2 Hz) mientras haya cualquier alerta
    assign buzzer = (|alertas) & fase[1];

    // ------------------------------------------------------------------------
    // Mensajes hacia la app
    // ------------------------------------------------------------------------
    generador_mensajes #(.N(N)) u_mensajes (
        .clk            (clk),
        .reset          (reset),
        .tick_1s        (tick_1s),
        .estados        (estados),
        .ids_reserva    (ids_reserva),
        .ids_intruso    (ids_intruso),
        .restantes      (restantes),
        .rechazo        (rechazo),
        .rechazo_cajon  (rechazo_cajon),
        .rechazo_motivo (rechazo_motivo),
        .autos_dentro   (autos_dentro),
        .lugares_libres (lugares_libres),
        .enviar_todo    (sol_estado),
        .tx_ocupado     (tx_ocupado),
        .tx_dato        (tx_dato),
        .tx_iniciar     (tx_iniciar)
    );

    // ------------------------------------------------------------------------
    // LEDs de la tarjeta
    // ------------------------------------------------------------------------
    reg ultimo_rechazo;
    always @(posedge clk or posedge reset) begin
        if (reset)
            ultimo_rechazo <= 1'b0;
        else if (rechazo)
            ultimo_rechazo <= 1'b1;
        else if (cmd_valido)
            ultimo_rechazo <= 1'b0;
    end

    assign LEDR[3:0] = presente;
    assign LEDR[7:4] = alertas;
    assign LEDR[8]   = ultimo_rechazo;
    assign LEDR[9]   = lleno;

    // ------------------------------------------------------------------------
    // Displays de 7 segmentos
    // ------------------------------------------------------------------------
    wire [2:0] estado_sel   = estados[3*SW[1:0] +: 3];
    wire [5:0] segundos_sel = restantes[6*SW[1:0] +: 6];
    wire       mostrar_t    = (estado_sel == RESERVADO);

    reg [4:0] simbolo_estado;
    always @(*) begin
        case (estado_sel)
            DISPONIBLE:  simbolo_estado = 5'd13;   // d
            RESERVADO:   simbolo_estado = 5'd17;   // r
            VERIFICANDO: simbolo_estado = 5'd18;   // U
            OCUPADO:     simbolo_estado = 5'd19;   // o
            ALERTA:      simbolo_estado = 5'd10;   // A
            default:     simbolo_estado = 5'd20;   // -
        endcase
    end

    wire [5:0] unidades     = segundos_sel % 6'd10;
    wire [5:0] decenas      = segundos_sel / 6'd10;
    wire [4:0] sim_unidades = mostrar_t ? unidades[4:0] : 5'd20;   // '-' si no está apartado
    wire [4:0] sim_decenas  = mostrar_t ? decenas[4:0]  : 5'd20;

    decodificador_7seg u_hex0 (.simbolo(sim_unidades),                    .hex(HEX0));
    decodificador_7seg u_hex1 (.simbolo(sim_decenas),                     .hex(HEX1));
    decodificador_7seg u_hex2 (.simbolo(simbolo_estado),                  .hex(HEX2));
    decodificador_7seg u_hex3 (.simbolo({3'b000, SW[1:0]} + 5'd1),        .hex(HEX3));
    decodificador_7seg u_hex4 (.simbolo({1'b0, autos_dentro}),            .hex(HEX4));
    decodificador_7seg u_hex5 (.simbolo({1'b0, lugares_libres}),          .hex(HEX5));

endmodule
