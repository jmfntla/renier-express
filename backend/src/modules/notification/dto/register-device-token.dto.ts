import { ApiProperty } from '@nestjs/swagger';
import { IsIn, IsString } from 'class-validator';

/** Names a device by its FCM token. Body of `DELETE /notifications/device-token`. */
export class DeviceTokenDto {
  @ApiProperty({ example: 'dGhpcyBpcyBhIGZha2UgRkNNIHRva2VuIGV4YW1wbGU' })
  @IsString()
  token!: string;
}

export class RegisterDeviceTokenDto extends DeviceTokenDto {
  @ApiProperty({ example: 'android', enum: ['android', 'ios', 'web'] })
  @IsIn(['android', 'ios', 'web'])
  platform!: 'android' | 'ios' | 'web';
}
