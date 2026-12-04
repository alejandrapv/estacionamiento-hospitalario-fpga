
module sensor_cajon #(
    parameter ACTIVO_BAJO   = 1,          
    parameter CICLOS_FILTRO = 2_500_000   
)(
    input  wire clk,
    input  wire reset,
    input  wire senal_cruda,   
    output reg  presente,      
    output reg  llego,        
    output reg  salio          

    reg        sinc1, sinc2;
    reg [31:0] contador;

    wire deteccion = ACTIVO_BAJO ? ~sinc2 : sinc2;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            sinc1    <= ACTIVO_BAJO ? 1'b1 : 1'b0;
            sinc2    <= ACTIVO_BAJO ? 1'b1 : 1'b0;
            contador <= 32'd0;
            presente <= 1'b0;
            llego    <= 1'b0;
            salio    <= 1'b0;
        end
        else begin
            
            sinc1 <= senal_cruda;
            sinc2 <= sinc1;

            llego <= 1'b0;
            salio <= 1'b0;

            if (deteccion == presente) begin
                contador <= 32'd0;
            end
            else if (contador >= CICLOS_FILTRO - 1) begin
                contador <= 32'd0;
                presente <= deteccion;
                if (deteccion)
                    llego <= 1'b1;
                else
                    salio <= 1'b1;
            end
            else begin
                contador <= contador + 1'b1;
            end
        end
    end

endmodule
