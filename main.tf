terraform {
    required_version = ">= 1.5.0"

    required_providers {
        aws = { 
        source = "hashicorp/aws" 
        version = ">=4.0" }
    }
}

provider "aws" {
    region = var.region
}

#--------------------------------
# Dynamodb Table
#------------------------------

resource "aws_dynamodb_table" "todo_table" {
    name =  var.table_name
    billing_mode = "PAY_PER_REQUEST"
    hash_key = "id"

    attribute {
        name = "id"
        type = "S"
    }

    server_side_encryption {
        enabled = true
    }

    point_in_time_recovery {
        enabled = true
    }

    tags = {
        Environment = var.env
        Name = var.table_name
    }
}

# ----------------------
# IAM Role & Policy for Lambda (least privilege)
# ----------------------

data "aws_iam_policy_document" "lambda_assume" {
    statement {
        actions = ["sts:AssumeRole"]
        principals {
            type = "Service"
            identifiers = ["lambda.amazonaws.com"]
        }
    }
}

resource "aws_iam_role" "lambda_role" {
    name = "${var.project}-lambda-role"
    assume_role_policy = data.aws_iam_policy_document.lambda_assume.json 
    tags = {
        Environment = var.env
    }

}


data "aws_iam_policy_document" "lambda_policy" {
    statement {
      sid = "DyanmoDBAccess"
      actions = [
        "dynamodb:PutItem",
        "dynamodb:GetItem",
        "dynamodb:UpdateItem",
        "dynamodb:DeleteItem",
        "dynamodb:Scan",
        "dynamodb:Query"
      ]

      resources = [aws_dyanamodb_table.todo_table.arn]
    }

    statement {
      sid = "CloudWatchLogs"
      actions = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ]

      resources = ["arn:aws:logs:*:*:*"]
    }
}

resource "aws_iam_policy" "lambda_policy" {
    name = "${var.project}-lambda-policy"
    policy = data.aws_iam_policy_document.lambda_policy.json
}

resource "aws_iam_role_policy_attachment" "attach_policy" {
    role = aws_iam_role.lambda_role.name
    policy_arn = aws_iam_policy.lambda_policy.arn
}

data "archive_file" "lambda_zip" {
    type = "zip"
    source_file = "${path.module}/lambda/handler.py"
    output_path = "{path.module}/lambda/lambda.zip"
}

# ----------------------
# Lambda function
# ----------------------

resource "aws_lambda_function" "todo" {
    function_name = "${var.project}-function"
    role = aws_iam_role.lambda_role.arn
    handler = "handler.lambda_handler"
    runtime = "python3.11"

    filename = data.archive_file.lambda_zip.output_path
    source_code_hash = data.archive_file.lambda_zip.output_base64sha256

    environment {
    variables = {
      TABLE_NAME = aws_dynamodb_table.todo_table.name
    }
  }

  timeout = 15
  tags = {
    Environment = var.env
  }
}


